#!/usr/bin/env python3
"""Verify the mac32 livery importer with small, locally generated ZIP fixtures."""

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile


HARNESS = r"""
#include <stdio.h>
#include "dirt3_livery.h"

int main(int argc, char **argv)
{
    if (argc != 4) return 2;
    dirt3_livery_prepare(argv[1], argv[2]);
    char replacement[PATH_MAX];
    FILE *file = fopen(dirt3_livery_path(argv[3], replacement), "rb");
    if (!file) return 1;
    if (fseek(file, 4, SEEK_SET) != 0) return 1;
    int byte = fgetc(file);
    fclose(file);
    if (byte == EOF) return 1;
    putchar(byte);
    return 0;
}
"""

KINDS = ("", "_gr", "_sn", "_tm")


def names(car="kad", slot="04", quality="high"):
    return [f"{car}_tex{kind}_{quality}_{slot}.pssg" for kind in KINDS]


def archive(path, members):
    with ZipFile(path, "w", compression=ZIP_DEFLATED) as output:
        for name, value in members:
            output.writestr(name, value)


def main(runtime):
    source = runtime / "src"
    with tempfile.TemporaryDirectory(prefix="dirt3-livery-test-") as tmp:
        work = Path(tmp)
        harness = work / "probe.c"
        harness.write_text(HARNESS)
        program = work / "test"
        subprocess.run(["/usr/bin/clang", "-Wextra", "-Wall", "-Werror", "-I", str(source),
                        "-o", str(program), str(harness), str(source / "dirt3_livery.m"),
                        "-framework", "Foundation", "-larchive"], check=True)
        game = work / "game"
        folder = game / "cars/models/kad/livery_04/textures_high"
        folder.mkdir(parents=True)
        for name in names():
            (folder / name).write_bytes(b"PSSG0")
        low_name = names(quality="low")[0]
        low_file = folder.with_name("textures_low") / low_name
        low_file.parent.mkdir()
        low_file.write_bytes(b"PSSG0")
        mod_folder = work / "mods"
        mod_folder.mkdir()
        env = dict(os.environ, TMPDIR=str(work))

        def verify(expected, request=folder / names()[0]):
            result = subprocess.run(
                [str(program), str(mod_folder), str(game), str(request)],
                env=env, cwd=game, capture_output=True, check=True,
            )
            assert result.stdout == expected, (expected, result.stdout, result.stderr)
            assert not list(work.glob("dirt3-liveries.*")), "Temporary textures survived exit"

        verify(b"0")
        valid = [(name, b"PSSG1") for name in names()]
        examples = {
            "incomplete": valid[:-1],
            "different-slot": valid[:-1] + [(names(slot="05")[-1], b"PSSG1")],
            "traversal": valid[:-1] + [("../" + names()[-1], b"PSSG1")],
            "invalid-header": valid[:-1] + [(names()[-1], b"TEXT1")],
            "duplicate-name": valid + [(names()[0].upper(), b"PSSG2")],
        }
        for label, members in examples.items():
            test_archive = mod_folder / (label + ".zip")
            archive(test_archive, members)
            verify(b"0")
            test_archive.unlink()
        first = mod_folder / "01.zip"
        archive(first, [(name.upper(), data) for name, data in valid])
        verify(b"1")
        verify(b"1", (folder / names()[0]).relative_to(game))
        verify(b"1", (folder / names()[0]).resolve())
        second = mod_folder / "02.zip"
        archive(second, [(name, b"PSSG2") for name in names()])
        verify(b"1")
        first.unlink()
        verify(b"2")
        second.unlink()
        verify(b"0")
        outside = work / "outside.zip"
        archive(outside, valid)
        first.symlink_to(outside)
        verify(b"0")
        first.unlink()

        high_path = (folder / names()[0]).relative_to(game).as_posix()
        low_path = low_file.relative_to(game).as_posix()
        archive(first, [("DiRT 3/" + high_path, b"PSSGH"), (low_path, b"PSSGL")])
        verify(b"H")
        verify(b"L", low_file)
        verify(b"0", folder / names()[1])
        for invalid in (
            [(high_path, b"PSSG1"), ("DiRT 3/" + high_path.upper(), b"PSSG2")],
            [(high_path, b"PSSG1"), ("../" + low_path, b"PSSG2")],
            [(high_path, b"PSSG1"), (low_path.replace("textures_low", "textures_high"), b"PSSG2")],
            [(high_path, b"PSSG1"), (low_path.replace("livery_04", "livery_05"), b"PSSG2")],
            [(high_path, b"PSSG1"), (names()[1], b"PSSG2")],
        ):
            archive(first, invalid)
            verify(b"0")
            verify(b"0", low_file)
        first.unlink()

        managed = mod_folder / "Ford RS200"
        high_source = managed / high_path
        low_source = managed / low_path
        high_source.parent.mkdir(parents=True)
        low_source.parent.mkdir()
        high_source.write_bytes(b"PSSGH")
        low_source.write_bytes(b"PSSGL")
        verify(b"H")
        verify(b"L", low_file)
        verify(b"0", folder / names()[1])
        low_source.write_bytes(b"PSSG2")
        verify(b"2", low_file)
        high_source.unlink()
        high_source.symlink_to(folder / names()[0])
        verify(b"0")
        verify(b"0", low_file)
        shutil.rmtree(managed)
        verify(b"0")
        verify(b"0", low_file)
        external = work / "external"
        (external / high_path).parent.mkdir(parents=True)
        (external / high_path).write_bytes(b"PSSG9")
        managed.symlink_to(external, target_is_directory=True)
        verify(b"0")
        assert all((folder / name).read_bytes() == b"PSSG0" for name in names())
        assert low_file.read_bytes() == b"PSSG0"
    print("All livery import, conflicts, fallback and cleanup checks passed.")


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())

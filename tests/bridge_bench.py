"""Reproduce the optional call benchmark or summarize a saved CSV."""
import argparse
import csv
import os
from pathlib import Path
from statistics import median
import subprocess
import tempfile


ORDER = "ABBABAAB"
COLUMNS = ("run", "mode", "batch", "calls", "memchr_ns", "memcpy_ns", "tsd_ns")


def collect(runtime, path):
    env = {k: v for k, v in os.environ.items() if not k.startswith("MAC32_")}
    source = Path(__file__).with_suffix(".c")
    with tempfile.TemporaryDirectory() as work:
        test = Path(work) / "measure"
        subprocess.run(["/usr/bin/clang", "-target", "i386-apple-macos10.9", "-O2",
                        "-fno-builtin", "-fno-stack-protector", "-nostdlib",
                        "-Wl,-undefined,dynamic_lookup", source, runtime / "guest/libSystem.tbd",
                        "-o", test], check=True, env=env)
        with path.open("x", newline="") as stream:
            writer = csv.writer(stream, lineterminator="\n")
            writer.writerow(COLUMNS)
            for run, mode in enumerate(ORDER, 1):
                settings = dict(env)
                if mode == "A":
                    settings.update(MAC32_GENERIC_CALLS="1", MAC32_HOSTCALLS="1")
                output = subprocess.check_output([runtime / "mac32", test], env=settings, text=True)
                for row in csv.reader(output.splitlines()):
                    writer.writerow([run, mode, *row])


def report(path):
    with path.open(newline="") as stream:
        rows = csv.reader(stream)
        if tuple(next(rows, ())) != COLUMNS:
            raise ValueError("Unexpected columns")
        records = list(rows)
    if len(records) != 8 * len(ORDER):
        raise ValueError("Incomplete series")
    samples = {"A": [], "B": []}
    for run, mode in enumerate(ORDER, 1):
        batch = records[(run-1)*8:run*8]
        for i, row in enumerate(batch, 1):
            if (len(row) != len(COLUMNS) or row[:4] != [str(run), mode, str(i), "262144"]
                    or any(int(t) <= 0 for t in row[4:])):
                raise ValueError(f"Bad observation: run {run}, batch {i}")
        samples[mode].append([median(int(row[j]) / int(row[3]) for row in batch)
                              for j in range(4, len(COLUMNS))])
    for j, field in enumerate(COLUMNS[4:]):
        a, b = [median(row[j] for row in samples[key]) for key in ("A", "B")]
        print(f"{field}: {a:.3f} → {b:.3f} ns/call ({100*(b/a-1):+.2f}%)")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("csv", type=Path)
    cli.add_argument("--runtime", type=Path, help="Built mac32 directory; create a new CSV")
    args = cli.parse_args()
    if args.runtime:
        collect(args.runtime.resolve(), args.csv)
    report(args.csv)

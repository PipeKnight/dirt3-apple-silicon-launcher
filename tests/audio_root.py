"""Exercise the actual i386 edit and diagnostic with synthetic guest code.

python3 tests/audio_root.py /path/to/built/mac32 [packaged-mac32-executable]
"""
import ast
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


runtime = Path(sys.argv[1]).resolve()
engine = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else runtime / "mac32"
source = (runtime / "patches/dirt3_2015_version.c").read_text()
base = 0xba50


def fixture(work):
    # Satisfy the runtime's existing Steam fingerprint without game files.
    # Use only the edit-site signatures, with small stand-ins for the callees.
    code = bytearray(0x1710000)

    def put(address, data):
        offset = address - base
        code[offset:offset + len(data)] = data

    steam = source.split('.name = "Steam 1.0.3', 1)[1]
    for address, literal in re.findall(r'SIG\((0x\w+), 0xba50,\s*([^)]+)\)', steam):
        parts = re.findall(r'"[^"]+"', literal)
        put(int(address, 16), b"".join(ast.literal_eval("b" + part) for part in parts))
    video = 0x21ad2c
    labels = int.from_bytes(code[video-base+14:video-base+18], "little")
    put(video + labels - 5, b"true\0false\0")

    put(0xba37a0, bytes.fromhex("8b 44 24 08 c3"))  # parse: return supplied status
    put(0xba3b07, bytes.fromhex("89 c6 e9 91 00 00 00"))  # use supplied non-null node
    put(0xba3b9d, bytes.fromhex("31 f6 89 f0 83 c4 2c 5e 5f 5b 5d c3"))
    put(0xdf5e02, bytes.fromhex("89 c6 e9 88 00 00 00"))  # return name via cleanup
    put(0xba39b0, bytes.fromhex("8b 44 24 04 ff 00 c3"))  # count document cleanups
    put(0xba1d50, b"\xc3")
    put(0xdf5ea4, bytes.fromhex("89 f0 83 c4 10 5e 5f 5b 5d c3"))

    (work / "sites.bin").write_bytes(code)
    (work / "entry.s").write_text("""
.text
.globl _sites, _probe
_sites:
    .incbin "sites.bin"
_probe:
    pushl %ebp
    movl %esp, %ebp
    pushl %ebx
    pushl %edi
    pushl %esi
    subl $16, %esp
    movl 8(%ebp), %ebx
    movl 12(%ebp), %esi
    movl 16(%ebp), %edi
    subl $0xb84367, %edi
    jmp _sites + (0xdf5dc4 - 0xba50)
""")
    return code


with tempfile.TemporaryDirectory() as temp:
    work = Path(temp)
    code = fixture(work)
    game = work / "DiRT 3 Complete Edition"
    test = Path(__file__).with_name("audio_root_i386.c").resolve()

    def build():
        subprocess.run(["xcrun", "clang", "-target", "i386-apple-macos10.9",
                        "-ffreestanding", "-fno-stack-protector", "-nostdlib", "-Wl,-w",
                        "-Wl,-undefined,dynamic_lookup", "entry.s", test,
                        runtime / "guest/libSystem.tbd", "-o", game], cwd=work, check=True)

    def run(*extra, trace=True):
        env = dict(os.environ, MAC32_DIRT3_NO_AUDIO_TRACE="0" if trace else "1")
        result = subprocess.run([engine, game, *extra], cwd=work, env=env,
                                capture_output=True, timeout=30, text=True)
        if result.returncode:
            raise RuntimeError(f"guest exit {result.returncode}: {result.stderr}")
        return result.stderr

    build()
    log = run()
    assert "root guard: active" in log and log.count("missing root") == 1, log
    assert "varieties label=._test.var bytes=4 header=AppleDouble" in log, log
    assert "missing root" not in run(trace=False)
    # A changed cleanup must disable the whole edit.
    code[0xdf5e91 - base] ^= 1
    (work / "sites.bin").write_bytes(code)
    build()
    assert "instruction mismatch" in run("check-only")
    print("Steam audio: null, valid, parse error, trace off and signature mismatch passed")

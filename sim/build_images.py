"""Assemble and link the course programs at the SoC reset address.
Usage: python sim/build_images.py [LLVM bin directory]
The committed images let both simulators run without an assembler.
"""
import argparse
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
BASE = 0x1C000000


def assemble(name, tools_dir, temp):
    def run(tool, *args):
        program = shutil.which(tool, path=str(tools_dir) if tools_dir else None)
        if program is None:
            raise SystemExit(f"Cannot find {tool}. Supply the LLVM bin directory.")
        subprocess.run([program, *args], check=True)

    source = ROOT / "func" / (name + ".s")
    obj = temp / (name + ".o")
    elf = temp / (name + ".elf")
    binary = temp / (name + ".bin")
    run("llvm-mc", "-triple=mipsel-none-elf", "-mcpu=mips32", "-filetype=obj", source, "-o", obj)
    run("ld.lld", "-m", "elf32ltsmip", "-Ttext", hex(BASE), "-e", "_start", obj, "-o", elf)
    run("llvm-objcopy", "-O", "binary", "--only-section=.text", elf, binary)
    words = [word for (word,) in struct.iter_unpack("<I", binary.read_bytes())]
    stem = "inst_ram" if name == "test" else name
    (ROOT / "func" / (stem + ".mif")).write_text(
        "".join(f"{word:032b}\n" for word in words), encoding="ascii")
    if name == "test":
        (ROOT / "func/obj/inst_ram.coe").write_text(
            "memory_initialization_radix=16;\nmemory_initialization_vector=\n"
            + ",\n".join(f"{word:08x}" for word in words) + ";\n", encoding="ascii")
    print(f"{name}: {len(words)} words")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("llvm_bin", nargs="?", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as scratch:
        for program in ("test", "calendar"):
            assemble(program, args.llvm_bin, Path(scratch))

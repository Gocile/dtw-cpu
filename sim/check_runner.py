"""Check that reference errors and timeouts cannot be reported as PASS."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
BINARY = ROOT / "obj_dir/Vsoc_lite_top"
original = (ROOT / "trace/golden_trace.txt").read_text().splitlines()


def run_case(name, args, expected):
    result = subprocess.run(
        [str(BINARY), "--no-wave", *args], cwd=ROOT,
        text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30,
    )
    if result.returncode == 0 or "Test PASS!!!" in result.stdout or expected not in result.stdout:
        raise AssertionError(f"{name}: unexpectedly accepted or wrong failure\n{result.stdout}")
    print(f"PASS: {name} rejected (exit {result.returncode})")


with tempfile.TemporaryDirectory(prefix="weihai-mips-check-") as temp:
    directory = Path(temp)
    changed = original.copy()
    changed[0] = "1 1c000000 0c 00000000"
    cases = [
        ("wrong value", changed, "trace mismatch"),
        ("truncated reference", original[:1], "extra writeback"),
        ("extra reference", original + [original[-1]], "reached END_PC"),
        ("empty reference", [], "no comparisons"),
        ("malformed reference", ["invalid"], "Malformed reference"),
    ]
    for index, (name, lines, expected) in enumerate(cases):
        path = directory / f"reference-{index}.txt"
        path.write_text("\n".join(lines) + "\n")
        run_case(name, ["--trace-ref", str(path)], expected)
    run_case("missing reference", ["--trace-ref", str(directory / "missing.txt")], "Cannot open")
    run_case("timeout", ["--max-cycles", "10"], "timeout")
print("Runner checks PASS: 7/7 failure cases rejected.")

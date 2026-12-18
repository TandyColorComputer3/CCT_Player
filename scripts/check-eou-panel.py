#!/usr/bin/env python3
"""Check the compact player's synthetic OPL2 captures. Inspect the screens separately."""
import argparse
from pathlib import Path
from runpy import run_path

# Reuse the existing Mega Mini MPI transaction decoder.
capture = run_path(str(Path(__file__).with_name("check-eou-gates.py")))["capture"]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def notes(path):
    """Only the unlooped $5A, $61 and short-wait test fixtures."""
    raw = path.read_bytes()
    require(raw[:4] == b"Vgm " and not any(raw[28:32]), "wrong fixture")
    pos = 52 + int.from_bytes(raw[52:56], "little")
    writes = []
    while raw[pos] != 0x66:
        op = raw[pos]
        if op == 0x5a:
            writes.append((0, raw[pos + 1], raw[pos + 2]))
        else:
            require(op == 0x61 or 0x70 <= op <= 0x7f, "unexpected opcode")
        pos += 1 if op >= 0x70 else 3
    return writes


def check(root, mode):
    log = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in log, "incomplete capture")
    for a, b in [("startup.before", "startup.after"), ("os9boot.before", "os9boot.after"),
                 ("cctplay", "readback"), ("cctsound", "driver-back")]:
        require((root / a).read_bytes() == (root / b).read_bytes(), a)
    for ext in ("irq", "svc", "map", "dat"):
        before = (root / ("before." + ext)).read_bytes()
        require(before and before == (root / ("final." + ext)).read_bytes(), ext)
    owners = [int(s.split()[1]) for s in log if s.startswith("OWNER")]
    require(owners == ([2, 1] if mode == "stop" else [2]), "foreground ownership")
    keys = [int(s.split()[1]) for s in log if s.startswith("KEY")]
    expected = {"browse": [98, 10, 9, 8, 98], "switch": [98, 10, 9, 10, 13],
                "reject": [98, 13, 8, 12, 13, 98], "stop": [113, 115], "finish": [113, 102]}
    require(keys == expected[mode], "unexpected input")
    queue = [s.split() for s in log if s.startswith("QUEUE ")]
    starts = [float(q[1]) for q in queue if q[2] == "Start"]
    require(len(starts) == (1 if mode == "finish" else 2), "start count")
    require(sum(q[2] == "Term" for q in queue) == len(owners), "teardown")
    require(all(q[2] != "Starved" for q in queue), "queue starvation")
    counts = []
    for i, start in enumerate(starts):
        end, action = next((float(q[1]), q[2]) for q in queue
                           if float(q[1]) > start and q[2] in ("Stop", "Complete"))
        cut = i == 0 and mode in ("switch", "stop")
        require(action == ("Stop" if cut else "Complete"), "wrong ending")
        score = notes(root.parent / "single" if i else root / "long")
        actual = [write for _, write in capture(root, start, end)]
        if cut:
            require(0 < len(actual) < len(score), "missing cancellation")
            score = score[:len(actual)]
        require(actual == score, "register sequence")
        counts.append(len(actual))
    print(f"PASS {root.name}  {counts} ordered writes, expected keys, ownership and teardown")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("browse", "switch", "reject", "stop", "finish"))
    parser.add_argument("captures", type=Path, nargs="+")
    args = parser.parse_args()
    for path in args.captures:
        check(path, args.mode)

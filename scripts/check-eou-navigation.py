#!/usr/bin/env python3
"""Measure the scheduled key, input handler and next frame in eou-navigation.lua."""
import argparse
from pathlib import Path
from runpy import run_path
from statistics import median

from coco_opl_format import parse_vgm

here = Path(__file__).resolve().parent
launch = run_path(str(here / "check-eou-launch.py"))
refills = run_path(str(here / "check-eou-refills.py"))


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check(root, first=254):
    launch["check"](root)
    template = (here.parent / "mame/eou-navigation.lua").read_bytes()
    expected = template.replace(b"local t=254+", f"local t={first}+".encode())
    require((root / "tasks.lua").read_bytes() == expected, "wrong key schedule")
    log = (root / "run.log").read_text().splitlines()
    keys = [int(s.split()[1]) for s in log if s.startswith("KEY")]
    require(keys == [98, 10, 9, 8, 98] * 3, "unexpected key sequence")
    queue = [s.split() for s in log if s.startswith("QUEUE ")]
    start = next(float(row[1]) for row in queue if row[2] == "Start")
    end = next(float(row[1]) for row in queue if row[2] == "Complete")
    ready = [int(row[-1]) for row in queue if row[2] == "Published" and float(row[1]) < end]
    require(len(ready) == 83 and ready[23] == 24, "missing block")
    require(abs(end - start - 360) < 0.1, "wrong duration")
    song = root / "long"
    require(song.read_bytes() == refills["fixture"](6), "wrong dense fixture")
    events = parse_vgm(song)["events"]
    writes = list(refills["writes"](root / "bus.csv", start, end))
    require([(r, v) for r, v, _ in writes] == [(r, v) for _, _, r, v in events],
            "wrong OPL sequence")
    print(f"{len(events)} ordered writes, minimum {min(ready[24:])} blocks at refill")
    print(refills["timing"](root / "irq.csv", start, end, [e[0] for e in events],
                            [w[2] for w in writes], 22))

    results = [s.split() for s in log if s.startswith("RESULT ")]
    inputs = [float(r[1]) for r in results if r[2] == "input"]
    paints = [float(r[1]) for r in results if r[2] == "paint" and r[3] == "0"]
    schedule = [first + 65 * cycle + delta for cycle in range(3) for delta in (0, 12, 20, 38, 58)]
    last_read = max(float(s.split()[1]) for s in log if s.startswith("READ "))
    latency, frames = [], []
    for t, received, limit in zip(schedule, inputs, schedule[1:] + [last_read], strict=True):
        painted = next((p for p in paints if p > received), end)
        require(start < t <= received < painted < min(limit, last_read), f"late frame at {t}")
        latency.append(received - t)
        frames.append(painted - t)
    for label, times in (("input", latency), ("frame", frames)):
        print(f"{label} seconds: first five peak {max(times[:5]):.3f}, "
              f"all 15 median {median(times):.3f}, peak {max(times):.3f}")
        print("  " + " ".join(f"{t:.3f}" for t in times))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path, nargs="+")
    parser.add_argument("--first", type=int, default=254,
                        help="first key in seconds, must match the captured Lua schedule")
    args = parser.parse_args()
    for path in args.captures:
        check(path, args.first)

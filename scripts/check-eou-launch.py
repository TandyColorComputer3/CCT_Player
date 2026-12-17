#!/usr/bin/env python3
"""Check the stock EOU disk-first launch, natural completion and replay capture.

Use alongside check-eou-gates.py for the actual OPL register sequence.
The launch fixture starts diskstress before one long song and runs one
short song after the disk job exits. Its observer records both modules.
"""
import argparse
import csv
from pathlib import Path


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check(root):
    lines = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in lines, "observer did not finish")
    snapshots = [s for s in lines if "SNAPSHOT" in s and float(s.split()[0]) >= 112]
    for process in ("=gshell", "=gcalc", "=GCal"):
        require(snapshots and all(process in s for s in snapshots), f"missing {process}")
    require(any("=diskstress" in s and "=cctplay" in s for s in snapshots),
            "no simultaneous player and reader snapshot")
    for file in ("startup", "os9boot"):
        require((root / (file + ".before")).read_bytes() ==
                (root / (file + ".after")).read_bytes(), f"{file} changed")
    for ext in ("map", "irq", "svc", "dat"):
        before = (root / ("before." + ext)).read_bytes()
        for phase in ("settled", "final"):
            require(before and before == (root / (phase + "." + ext)).read_bytes(),
                    f"{phase} {ext} differs")
    reads = [s.split() for s in lines if s.startswith("READ ")]
    require([int(r[2]) for r in reads] == list(range(3200, 0, -1)), "incomplete disk job")
    queue = [s.split() for s in lines if s.startswith("QUEUE ")]
    stages = [(r[2], float(r[1])) for r in queue
              if r[2] in ("Prepare", "Start", "Complete", "Starved", "Term")]
    require([k for k, _ in stages] == ["Prepare", "Start", "Complete", "Term"] * 2,
            "expected natural completion, teardown and successful replay")
    prepare, start, end = [t for _, t in stages[:3]]
    with (root / "alloc.csv").open() as stream:
        rows = list(csv.DictReader(stream))
    # IOMan requests M$Mem bytes from the driver's OS-9 header.
    storage = int.from_bytes((root / "driver-back").read_bytes()[11:13], "big")
    require(storage in (31, 35), "unknown installer storage size")
    attempts = [r for r in rows if int(r["requested"]) == storage and float(r["time"]) < prepare]
    require(1 <= len(attempts) <= 16, "missing or unbounded attachment")
    first = float(attempts[0]["time"])
    require(float(reads[0][1]) < first < prepare < start < float(reads[-1][1]),
            "disk reads must span attachment and playback start")
    failures = [r for r in rows if r["error"] != "0"]
    require(all(r["error"] == "207" and r["pid"] == attempts[0]["pid"]
                and first <= float(r["time"]) < prepare for r in failures),
            "allocation failure outside the player's initial attachment")
    require(len(failures) == len(attempts) - 1, "unexpected retry count")
    overlap = sum(start < float(r[1]) < end for r in reads)
    require(overlap, "no reads during playback")
    print(f"PASS {root}  {len(attempts)} attachment attempts, {start-prepare:.3f} s to fill,"
          f" {overlap}/3200 reads during playback, replay and snapshots checked")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", nargs="+", type=Path)
    for path in parser.parse_args().captures:
        try:
            check(path)
        except ValueError as error:
            raise SystemExit(f"FAIL {path}  {error}") from error

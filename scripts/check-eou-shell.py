#!/usr/bin/env python3
"""Check the fixed Shell+ PID layout and workload in docs/EOU-SHELL-237.md."""
import argparse
import csv
from pathlib import Path


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check(root, mode):
    lines = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in lines, "observer incomplete")
    snapshots = {s.split()[2]: s for s in lines if "SNAPSHOT" in s and float(s.split()[0]) >= 112}
    for name, line in snapshots.items():
        for job in ("3(2)=gshell", "4(3)=gcalc", "6(0)=Shell", "7(3)=GCal"):
            require(job in line, f"{name} missing {job}")

    def children(name, dead, active=False):
        require("8(6)=diskstress" in snapshots[name], f"{name} reader missing")
        with (root / (name + ".csv")).open() as stream:
            rows = {int(r["pid"]): r for r in csv.DictReader(stream) if r["parent"] == "6"}
        require(set(rows) == {8, *dead} | ({10} if active else set()), f"{name} Shell children")
        for pid, row in rows.items():
            require(int(row["dead"]) == int(pid in dead), f"{name} PID {pid} state")
            if pid in dead:
                require(row["dat"] == "333e" * 8, f"{name} child still mapped")
        dat = (root / (name + ".dat")).read_bytes()
        # A live player can also spill a temporary allocation into slot 1.
        # Once it exits, only a descriptor below $4000 keeps that slot.
        mapped = active or any(int(r["page"], 16) < 0x40 for r in rows.values())
        require((dat[2:4] != b'\x33\x3e') == mapped, f"{name} system DAT slot 1")
        pages = (root / (name + ".map")).read_bytes()[:256]
        require(bool(pages[0x3f]) == mapped, f"{name} page $3F")
        for pid, row in rows.items():
            page = int(row["page"], 16)
            require(pages[page] and pages[page + 1], f"{name} PID {pid} descriptor pages")

    reads = [s.split() for s in lines if s.startswith("READ ")]
    require([int(r[2]) for r in reads] == list(range(3200, 0, -1)),
            f"reader incomplete, last counter {reads[-1][2] if reads else 'missing'}")
    with (root / "alloc.csv").open() as stream:
        for row in csv.DictReader(stream):
            require(row["error"] == "0" or (row["error"], row["pid"]) == ("207", "9"),
                    f"unexpected allocation failure {row}")
    commands = [s.split("\t")[2] for s in lines if "\tCOMMAND\t" in s and float(s.split()[0]) >= 132]
    play = "/h1/cctplay /h1/single &"
    failures = [s.split() for s in lines if s.startswith("RESULT ") and " attach 1 " in s
                and not s.endswith(" 207")]
    if mode == "waited":
        require(commands[:16] == [play, "W"] * 8 and not failures, "expected eight play/W pairs")
        for i in range(8):
            children(f"dead{i}", {9})
            children(f"end{i}", set())
        plays = 9
    else:
        first = play if mode == "probe" else "dir /h1 &"
        require(commands[:6] == [first, play, "W", "W", play, "W"], "unexpected command order")
        require(len(failures) == 1 and failures[0][-1] == "237", "expected one attach 237")
        children("one", {9})
        children("failed" + failures[0][1].split(".")[0], {9}, active=True)
        children("two", {9, 10})
        children("wait1", {9})
        children("wait2", set())
        children("three", {9})
        children("wait3", set())
        plays = 3 if mode == "probe" else 2

    results = [s.split() for s in lines if s.startswith("RESULT ")]
    loads = [r for r in results if r[2] == "load"]
    require(len(loads) == plays + len(failures) and all(r[3] == "0" for r in loads),
            "unexpected F$Load result")
    # Edition 3 attaches with IOMan storage alone. A 207 from the
    # subsequent claim also consumes one of the 16 attempts.
    claims = [r for r in results if r[2] == "claim"]
    attached = sum(r[2:4] == ["attach", "0"] for r in results)
    storage = int.from_bytes((root / "driver-back").read_bytes()[11:13], "big")
    if storage == 35:
        require(len(claims) == attached and sum(r[3] == "0" for r in claims) == plays,
                "missing claim or unexpected completion count")
        require(all(r[3] == "0" or r[3:] == ["1", "207"] for r in claims),
                "unexpected claim error")
    else:
        require(storage == 31 and attached == plays, "unexpected attachment count")
    attempts = 0
    for row in results:
        if row[2] == "load":
            attempts = 0
        elif row[2] == "attach":
            attempts += 1
            require(attempts <= 16, "attachment retry limit exceeded")
    phases = ["Prepare", "Start", "Complete", "Term"]
    queue = [s.split() for s in lines if s.startswith("QUEUE ")]
    require([r[2] for r in queue if r[2] in phases + ["Starved"]] == phases * plays,
            "unexpected playback or teardown sequence")
    starts = [float(r[1]) for r in queue if r[2] == "Start"]
    require(float(reads[0][1]) < starts[0] <= starts[-2] < float(reads[-1][1]) < starts[-1],
            "expected background playback during reads and foreground replay after")
    for ext in ("map", "irq", "svc", "dat"):
        before = (root / ("before." + ext)).read_bytes()
        for phase in ("settled", "final"):
            require(before and before == (root / (phase + "." + ext)).read_bytes(),
                    f"{phase} {ext} changed")
    for key in ("startup", "os9boot"):
        require((root / (key + ".before")).read_bytes() == (root / (key + ".after")).read_bytes(),
                f"{key} changed")
    print(f"PASS {root}  {len(failures)} expected 237, {plays} completions, 3200 reads, restored maps")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["probe", "control", "waited"])
    parser.add_argument("capture", type=Path)
    args = parser.parse_args()
    try:
        check(args.capture, args.mode)
    except ValueError as error:
        raise SystemExit(f"FAIL {args.capture}  {error}") from error

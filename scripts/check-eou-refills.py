#!/usr/bin/env python3
"""Generate a dense OPL3 fixture or check its first playback in an EOU capture.

Use with the research observer's run.log and bus.csv. The capture must also
contain the staged song (long). With --budget, match the data writes to
irq.csv too. Allocator cleanup and restart remain separate checks.
"""
import argparse
import csv
from bisect import bisect_right
from itertools import groupby
from pathlib import Path
from statistics import quantiles
from struct import pack_into


def fixture(minutes):
    # 540 groups of 61 writes, each followed by ten nominal NTSC frames.
    # The final 25 writes run into the next group without another wait.
    segment = bytearray()
    for group in range(541):
        for i in range(61 if group < 540 else 25):
            segment.extend((0x5F, 0x40 + i % 6, (group + i) % 64))
        if group < 540:
            segment.extend(b"\x62" * 10)
    song = bytearray(256) + segment * (minutes * 60 // 90) + b"\x66"
    pack_into("<4sII", song, 0, b"Vgm ", len(song) - 4, 0x151)
    pack_into("<I", song, 0x18, minutes * 60 * 44100)
    pack_into("<I", song, 0x34, 256 - 0x34)
    pack_into("<I", song, 0x5C, 14318180)
    return song


def require(condition, message):
    if not condition:
        raise ValueError(message)


def writes(path, start, end):
    """Read register/data pairs until the first mute, excluding OPL setup."""
    selected = False
    pair = []
    with path.open() as stream:
        for row in csv.DictReader(stream):
            t = float(row["time"])
            if t < start:
                continue
            if t > end:
                break
            value = int(row["value"], 16)
            if row["kind"] == "mpi":
                if selected:
                    require(value == 0x33 and len(pair) == 2, "incomplete MPI transaction")
                    (a, reg, _), (b, data, when) = pair
                    require((a, b) == (0xFF52, 0xFF53), "wrong OPL bank")
                    yield reg, data, when
                    pair.clear()
                selected = value == 0x34
            elif selected:
                pair.append((int(row["address"], 16), value, t))
    require(not selected, "missing MPI restore")


def timing(path, start, end, samples, times, budget):
    """Each fixture burst is separated by enough ticks to finish before the next."""
    with path.open() as stream:
        callbacks = [(float(t), float(us)) for t, us in csv.reader(stream)
                     if start <= float(t) <= end]
    require(callbacks, "missing interrupt trace")
    entries = [t for t, _ in callbacks]
    require(entries == sorted(entries), "unordered interrupts")
    errors = []
    delivered = []
    for i, (sample, t) in enumerate(zip(samples, times)):
        j = bisect_right(entries, t) - 1
        require(j >= 0 and (t - entries[j]) * 1e6 <= callbacks[j][1],
                f"write {i+1} outside callback")
        delivered.append(j)
        errors.append(1000 * (t - times[0] - sample / 44100))

    # Use the VGM waits to find bursts. Counting every 61 writes would miss
    # the 25 extra writes at each join between the 90-second segments.
    passes = {}
    pos = 0
    for sample, group in groupby(samples):
        size = sum(1 for _ in group)
        first = delivered[pos]
        require(pos == 0 or first > delivered[pos - 1], "two deadlines in a callback")
        for offset, actual in enumerate(delivered[pos:pos + size]):
            require(actual == first + offset // budget,
                    f"unexpected callback for write {pos+offset+1} at sample {sample}")
        passes[size] = (size + budget - 1) // budget
        pos += size
    worst = errors.index(max(errors))
    p95 = quantiles(errors, n=100, method="inclusive")[94]
    return (f"peak {errors[worst]:.3f} ms at {samples[worst]/44100:.3f} s"
            f" (write {worst+1}), p95 {p95:.3f} ms, earliest {min(errors):.3f} ms,"
            f" max callback {max(us for _, us in callbacks)/1000:.3f} ms,"
            f" writes per burst → callbacks {passes}")


def check(root, minutes, count, budget):
    song = fixture(minutes)
    require((root / "long").read_bytes() == song, "wrong dense fixture")
    log = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in log, "incomplete run")
    events = [line.split() for line in log if line.startswith("QUEUE ")]
    starts = [float(e[1]) for e in events if e[2] == "Start"]
    require(starts, "playback never started")
    first = [e for e in events if len(starts) == 1 or float(e[1]) < starts[1]]
    require(all(e[2] != "Starved" for e in first), "queue ran dry")
    ends = [float(e[1]) for e in first if e[2] == "Complete"]
    require(len(ends) == 1, "missing natural completion")
    start, end = starts[0], ends[0]
    require(abs(end - start - minutes * 60) < 0.1, "unexpected track duration")
    snapshots = [line for line in log if "SNAPSHOT" in line and start < float(line.split()[0]) < end]
    for name in ("gshell", "gcalc", "GCal"):
        require(snapshots and all("=" + name in line for line in snapshots), name + " missing")
    if count:
        require(any("=cctplay" in s and "=diskstress" in s for s in snapshots), "no overlap")
    else:
        require(all("=diskstress" not in s for s in snapshots), "disk job in control")
    reads = [line.split() for line in log if line.startswith("READ ")]
    require([int(r[2]) for r in reads] == list(range(count, 0, -1)), "wrong read sequence")
    overlap = sum(start < float(r[1]) < end for r in reads)
    require(overlap >= count * 0.9, "insufficient sustained disk activity")
    # Decode whole commands. Register and value bytes are operands.
    expected = []
    samples = []
    sample = 0
    i = 256
    while song[i] != 0x66:
        if song[i] == 0x62:
            sample += 735
            i += 1
        else:
            require(song[i] == 0x5F, "unexpected fixture opcode")
            expected.append((song[i+1], song[i+2]))
            samples.append(sample)
            i += 3
    actual = list(writes(root / "bus.csv", start, end))
    require([(r, v) for r, v, _ in actual] == expected, "write sequence mismatch")
    pubs = [int(e[-1]) for e in first if e[2] == "Published"]
    require(len(pubs) == len(expected) // 1600 + 1 and pubs[23] == 24, "unexpected block count")
    if budget:
        times = [t for _, _, t in actual]
        detail = timing(root / "irq.csv", start, end, samples, times, budget)
    load = f"{overlap}/{count} reads during playback" if count else "no disk job"
    print(f"PASS {root}  {len(expected)} ordered writes, {load},"
          f" {len(pubs)-24} refills, minimum {min(pubs[24:])} ready at publication")
    if budget:
        print(" ", detail)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--minutes", type=int, choices=(6, 12), default=6)
    parser.add_argument("--reads", type=int, choices=(0, 3200, 6400),
                        help="expected disk cycles, 0 for a no-load control")
    parser.add_argument("--budget", type=int, choices=(17, 22),
                        help="verify the measured IRQ batches and report lateness")
    parser.add_argument("--generate", type=Path, help="create a new VGM file")
    parser.add_argument("captures", type=Path, nargs="*")
    args = parser.parse_args()
    if not args.captures and not args.generate:
        parser.error("supply a capture directory or --generate")
    if args.generate:
        with args.generate.open("xb") as stream:
            stream.write(fixture(args.minutes))
    for path in args.captures:
        try:
            count = args.reads if args.reads is not None else args.minutes * 3200 // 6
            check(path, args.minutes, count, args.budget)
        except ValueError as error:
            raise SystemExit(f"FAIL {path}  {error}") from error

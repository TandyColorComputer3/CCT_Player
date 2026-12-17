#!/usr/bin/env python3
"""Measure melodic OPL3 key-bit intervals in a completed EOU research capture.

Uses the first playback, including one repeat if the VGM has a loop.
The measurements describe register writes. They cannot measure an envelope
or tell us what a particular patch sounds like.
"""
import argparse
import csv
from bisect import bisect_right
from collections import Counter
from pathlib import Path
from struct import pack_into

from coco_opl_format import NO_LOOP, parse_vgm


def require(ok, message):
    if not ok:
        raise ValueError(message)


def fixture(kind):
    """Build original test traffic with the same 736-sample ticks as CCT_QUEUE."""
    data = bytearray(256)
    position = 0

    def wait_sample(until):
        nonlocal position
        require(until >= position, "fixture time went backwards")
        left = until - position
        while left:
            count = min(left, 65535)
            data.extend((0x61, count & 255, count >> 8))
            left -= count
        position = until

    def wait(tick):
        wait_sample(tick * 736)

    on = bytes((0x5e, 0xb0, 0x20))
    off = bytes((0x5e, 0xb0, 0))
    setup = bytes((0x5f, 0x40, 63))
    data.extend(off)
    if kind == "attack":
        # Silent traffic only. Place the reference attack at write 441
        # and finish setup one callback later. The first wait restarts
        # the score clock after setup, as in the measured opening.
        data.extend(setup * 439 + on + setup * 40)
        wait_sample(315)
        data.extend(off)
        for start, count in ((12, 113), (42, 110), (72, 113)):
            # Two sample times 315 samples apart round to the same tick.
            # Only the number of writes before the final attack changes.
            first = (start - 1) * 736 + 93
            wait_sample(first)
            data.extend(setup * 60)
            wait_sample(first + 315)
            data.extend(setup * (count - 61) + on)
            wait(start)
            wait(start + 10)
            data.extend(off)
        wait(90)
    elif kind == "wrap":
        for start in (10, 0x7fff, 0xffff):
            wait(start)
            data.extend(setup * 88 + on)  # Four full callbacks before key-on.
            wait(start + 4)
            data.extend(off)
            wait(start + 8)
            data.extend(on + off)         # Intentional zero wait must survive.
        wait(65560)
    elif kind == "overlap":
        # B1 starts immediately. Four full callbacks put B0's attack at
        # tick 14. Giving B0 three ticks reaches the next handoff at 17.
        wait(10)
        data.extend(bytes.fromhex("5e b1 20") + setup * 87 + on)
        wait(14)
        data.extend(off)
        wait(17)
        data.extend(bytes.fromhex("5e b1 00 5e b2 20"))
        wait(27)
        data.extend(bytes.fromhex("5e b2 00"))
        wait(32)
    elif kind == "spacing":
        # Each full set of 22 setup writes postpones the attack by one tick.
        # Leave enough recovery time that each example starts on time.
        for start, groups, length in ((10, 2, 2), (30, 3, 3), (50, 4, 4),
                                      (70, 5, 4), (90, 0, 4)):
            wait(start)
            data.extend(setup * (22 * groups) + on)
            wait(start + length)
            data.extend(off)
        wait(100)
    else:
        # 86 writes per four ticks fit at 22 per tick only if batches can
        # share a callback. Always breaking at a wait stretches this track.
        wait(2)
        for _ in range(90):
            for size in (45, 41):
                data.extend(setup * size)
                wait_sample(position + 2 * 736)
    data.append(0x66)
    pack_into("<4sII", data, 0, b"Vgm ", len(data) - 4, 0x151)
    pack_into("<I", data, 0x18, position)
    pack_into("<I", data, 0x34, 256 - 0x34)
    pack_into("<I", data, 0x5c, 14318180)
    return data


def capture(root, start, end):
    """In this MPI setup $34 selects OPL and $33 restores the disk slot."""
    selected = False
    pending = None
    with (root / "bus.csv").open() as stream:
        for row in csv.DictReader(stream):
            t = float(row["time"])
            if not start <= t <= end:
                continue
            port = int(row["address"], 16)
            value = int(row["value"], 16)
            if row["kind"] == "mpi":
                require(pending is None, "slot switch inside a register pair")
                if selected:
                    require(value == 0x33, "missing MPI restore")
                selected = value == 0x34
                continue
            if not selected:
                continue
            if pending is None:
                require(port in (0xff50, 0xff52), "missing OPL address")
                pending = port, value
            else:
                address, register = pending
                require(port == address + 1, "wrong OPL port")
                yield t, ((address - 0xff50) // 2, register, value)
                pending = None
    require(not selected and pending is None, "unfinished OPL write")


def report_attacks(events, attacks, callbacks, entries, synthetic):
    """Relative to the first rising key bit. Excludes startup and pitch updates."""
    require(attacks, "no melodic attacks")
    first, origin = attacks[0]

    def late(pair):
        i, time = pair
        return (time - origin) * 1000 - (events[i][0] - events[first][0]) / 44.1

    peak = max(attacks, key=late)
    i, time = peak
    # These captures start at score position zero and use 736 samples/tick.
    deadlines = [(e[0] + 735) // 736 for e in events]
    begin = deadlines.index(deadlines[i])
    batches = Counter(callbacks[begin:i+1])
    first_irq = entries[callbacks[begin]]
    last_irq = entries[callbacks[i]]
    print(f"  {len(attacks)} attacks, {sum(late(a) > 100 for a in attacks)} over 100 ms,"
          f" peak {late(peak):.3f} ms at write {i+1} (score {events[i][0]/44100:.6f} s)")
    print(f"  deadline {deadlines[i]}, writes {begin+1}..{i+1}, batches {list(batches.values())},"
          f" first to last IRQ {(last_irq-first_irq)*1000:.3f} ms")
    if synthetic:
        sizes = [list(Counter(callbacks[deadlines.index(deadlines[j]):j+1]).values())
                 for j, _ in attacks[1:]]
        print("  synthetic batches", sizes)
        require(sizes == [[22]*5 + [3], [22]*5, [22]*5 + [3]], "unexpected burst split")
        require(106 < late(peak) < 109, "expected NTSC attack peak near 107 ms")


def check(root, strict, duration, report=False):
    song = parse_vgm(root / "long")
    events = song["events"]
    if song["loop_index"] != NO_LOOP:
        shift = song["total"] - song["loop_sample"]
        events += [(t + shift, b, r, v) for t, b, r, v in events[song["loop_index"]:]]
    log = (root / "run.log").read_text().splitlines()
    queue = [(float(s[1]), s[2]) for s in map(str.split, log) if s and s[0] == "QUEUE"]
    boundaries = [(t, k) for t, k in queue if k in ("Start", "Complete", "Starved", "Stop")]
    require("COMPLETE" in log and [k for _, k in boundaries[:2]] == ["Start", "Complete"],
            "missing natural completion")
    start, end = boundaries[0][0], boundaries[1][0]
    with (root / "irq.csv").open() as stream:
        irq = [(float(t), float(us)) for t, us in csv.reader(stream) if start <= float(t) <= end]
    entries = [t for t, _ in irq]
    require(entries and entries == sorted(entries), "missing or unordered IRQs")
    attacks = []
    callbacks = []
    active = {}
    intervals = []
    endpoints = {}
    zero = 0
    split_zero = 0
    for i, ((sample, bank, reg, value), (t, actual)) in enumerate(
            zip(events, capture(root, start, end), strict=True), 1):
        require(actual == (bank, reg, value), f"write {i} differs from VGM")
        if i == 1:
            origin = t
        j = bisect_right(entries, t) - 1
        require(j >= 0 and (t - entries[j]) * 1e6 <= irq[j][1], f"write {i} outside IRQ")
        if report:
            callbacks.append(j)
        require(not (bank == 0 and reg == 0xbd and value & 32), "rhythm mode")
        require(not (bank == 1 and reg == 4 and value & 63), "four-operator mode")
        if not 0xb0 <= reg <= 0xb8:
            continue
        key = bank, reg
        if value & 32:
            # A pitch update can rewrite B0..B8 without a new attack.
            if report and key not in active:
                attacks.append((i - 1, t))
            active.setdefault(key, (sample, t, j, i))
        elif key in active:
            first, began, callback, attack = active.pop(key)
            if sample == first:
                zero += 1
                split_zero += callback != j
                continue
            intervals.append(((sample - first) / 44.1, 1000 * (t - began), callback == j))
            endpoints[attack, i] = (intervals[-1][0], 1000 * (began - origin),
                                    1000 * (t - origin))
    require(not active, "open gate at end of fixture")
    short = sum(ms < 1 and wanted >= 1 for wanted, ms, _ in intervals)
    same = sum(shared for _, _, shared in intervals)
    print(f"{root}  {len(events)} ordered writes, {len(intervals)} positive gates,"
          f" {zero} zero waits, {short} compressed below 1 ms, {same} in one callback")
    if (root / "long").read_bytes() == fixture("overlap"):
        for channel, (target, actual, _) in enumerate(intervals):
            print(f"  B{channel} score {target:.3f} ms, observed {actual:.3f} ms")
    if report:
        report_attacks(events, attacks, callbacks, entries, (root / "long").read_bytes() == fixture("attack"))
    if strict:
        require(intervals and not same, "expected separated positive gates in this test")
    if duration:
        data = (root / "long").read_bytes()
        if data == fixture("wrap"):
            expected = [3, 3, 3]
            require(zero == 3 and not split_zero, "intentional zero waits changed")
        elif data == fixture("spacing"):
            expected = [1, 2, 3, 2, 4]
        elif data == fixture("overlap"):
            # B0 still gets three ticks. The next retry takes one tick,
            # moving the B1 release and B2 attack from tick 19 to 18.
            expected = [3, 8, 9]
        else:
            raise ValueError("duration check requires a wrap, spacing or overlap fixture")
        measured = [ms for _, ms, _ in intervals]
        print("  key-on to key-off (ms)", *(f"{ms:.3f}" for ms in measured))
        # Allow for the position of each write within a bounded IRQ.
        require(len(measured) == len(expected) and all(
            abs(ms - ticks * 16.688) < 3 for ms, ticks in zip(measured, expected)
        ), f"expected {expected} NTSC ticks")
    return endpoints


def compare(control, candidate, output):
    """Align on the first chip write so different launch times cancel out."""
    require(control.keys() == candidate.keys(), "different key transitions")
    counts = Counter()
    rows = []
    for pair, (target, start, stop) in control.items():
        _, new_start, new_stop = candidate[pair]
        change = abs(new_stop - new_start - target) - abs(stop - start - target)
        if change < -5:
            counts["improved"] += 1
        if change <= 5:
            continue
        attack = new_start - start
        release = new_stop - stop
        if attack > 5 and abs(release) <= 5:
            cause = "later attack"
        elif release > 5 and abs(attack) <= 5:
            cause = "later release"
        elif release < -5 and abs(attack) <= 5:
            cause = "earlier release"
        elif attack < -5 and abs(release) <= 5:
            cause = "earlier attack"
        else:
            cause = "other"
        counts[cause] += 1
        rows.append((*pair, cause, round(attack, 4), round(release, 4), round(change, 4)))
    print(f"Over 5 ms change in absolute error: {counts['improved']} improved,"
          f" {len(rows)} worsened ({counts['later release']} later releases,"
          f" {counts['later attack']} later attacks, {counts['earlier release']} earlier releases,"
          f" {counts['earlier attack']} earlier attacks, {counts['other']} other)")
    if output:
        with output.open("x", newline="") as stream:
            writer = csv.writer(stream)
            writer.writerow(("on_write", "off_write", "shift", "attack_ms", "release_ms",
                             "increase_in_absolute_error_ms"))
            writer.writerows(rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--generate", choices=("wrap", "pressure", "spacing", "overlap", "attack"))
    parser.add_argument("--check-duration", action="store_true",
                        help="check NTSC spacing, wrap or overlap (limited retries)")
    parser.add_argument("--require-separated", action="store_true",
                        help="for test music with multi-tick notes only")
    parser.add_argument("--attacks", action="store_true",
                        help="report rising key bits and check the NTSC attack fixture")
    parser.add_argument("--compare", type=Path, metavar="CONTROL",
                        help="compare one capture to a control using the same VGM")
    parser.add_argument("--setbacks", type=Path, help="new CSV for --compare")
    parser.add_argument("paths", type=Path, nargs="+")
    args = parser.parse_args()
    if args.setbacks and not args.compare:
        parser.error("--setbacks requires --compare")
    if args.compare and (args.generate or len(args.paths) != 1):
        parser.error("--compare requires one candidate capture")
    if args.generate:
        if len(args.paths) != 1 or args.require_separated or args.check_duration or args.attacks:
            parser.error("provide one new fixture filename")
        with args.paths[0].open("xb") as stream:
            stream.write(fixture(args.generate))
    else:
        for path in args.paths:
            try:
                result = check(path, args.require_separated, args.check_duration, args.attacks)
                if args.compare:
                    require((path / "long").read_bytes() == (args.compare / "long").read_bytes(),
                            "different source music")
                    compare(check(args.compare, False, False), result, args.setbacks)
            except ValueError as exc:
                raise SystemExit(f"FAIL {path}  {exc}") from exc

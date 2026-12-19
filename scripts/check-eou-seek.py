"""Compare SEEK26 playback with uninterrupted MAME bus and frame captures."""
import argparse
import csv
from pathlib import Path
import re


def require(ok, message):
    if not ok:
        raise ValueError(message)


def capture(path):
    lines = (path / "run.log").read_text().splitlines()
    require("COMPLETE" in lines and not any("Starved" in s for s in lines), path)
    for name in ("irq", "map", "svc", "dat"):
        before = (path / ("before." + name)).read_bytes()
        require(before and before == (path / ("final." + name)).read_bytes(), (path, name))
    for name in ("startup", "os9boot"):
        require((path / (name + ".before")).read_bytes() ==
                (path / (name + ".after")).read_bytes(), (path, name))
    frames = [(float(t), bytes.fromhex(data)) for _, t, data in
              (s.split() for s in lines if s.startswith("FRAME"))]
    return lines, frames


def songs(path, chip):
    lines, frames = capture(path)
    # Ignore other devices using the same addresses in a different MPI slot.
    slot = register = None
    writes = []
    with (path / "bus.csv").open() as bus:
        rows = csv.reader(bus)
        next(rows)
        for t, _, address, value in rows:
            port, byte = int(address, 16), int(value, 16)
            if port == 0xff7f:
                slot = byte & 15
            if slot != {"opl": 4, "psg": 1, "gmc": 0}[chip]:
                continue
            if chip == "gmc" and port == 0xff41:
                writes.append((float(t), byte))
            elif chip == "psg" and port == 0xff5e:
                register = byte
            elif chip == "opl" and port in (0xff50, 0xff52):
                register = byte + (256 if port == 0xff52 else 0)
            elif (chip == "opl" and port in (0xff51, 0xff53)) or (chip == "psg" and port == 0xff5f):
                writes.append((float(t), (register, byte)))
    queue = [(float(r[1]), r[2]) for r in (s.split() for s in lines if s.startswith("QUEUE "))]
    for start, action in queue:
        if action != "Start":
            continue
        end = next(t for t, a in queue if t > start and a in ("Stop", "Complete"))
        frame = next(b for t, b in frames if start <= t < end)
        minute, second = re.search(rb"(\d\d):(\d\d)", frame).groups()
        times, data = zip(*[(t - start, v) for t, v in writes if start <= t < end])
        yield int(minute) * 60 + int(second), times, data


def image(chip, data):
    if chip != "gmc":
        return dict(data)
    # SN76489 bytes without bit 7 continue the last selected register.
    latch, registers = None, {}
    for byte in data:
        if byte & 128:
            latch = (byte >> 4) & 7
        registers[latch, bool(byte & 128)] = byte
    return latch, registers


def compare(base, name, reference, chip):
    _, times, score = next(songs(base / reference, chip))
    first, forward, back = songs(base / name, chip)
    require(first[0] == 0 and first[2] == score[:len(first[2])], name)
    require(forward[0] > back[0] >= 0, name)
    for target, elapsed, data in (forward, back):
        # Align the end by time and content. Walk back to the restored
        # state. A last restored byte can equal the preceding score byte.
        for end, t in enumerate(times, 1):
            offset = t - elapsed[-1]
            if abs(offset - target) > 0.4 or score[end-70:end] != data[-70:]:
                continue
            i, j = end, len(data)
            while i and j and score[i-1] == data[j-1]:
                i, j = i-1, j-1
            while len(data) - j >= 70:
                if image(chip, score[:i]) == image(chip, data[:j]):
                    break
                i, j = i+1, j+1
            else:
                continue
            print(f"PASS {name} {target}s, {j} restore writes, {len(data)-j} ordered writes, "
                  f"last write offset {offset:.3f}s")
            break
        else:
            raise ValueError((name, target, "no matching restore and continuation"))


def progress(base):
    lines, frames = capture(base / "duration")
    queue = [(float(r[1]), r[2]) for r in (s.split() for s in lines if s.startswith("QUEUE "))]
    starts = [t for t, a in queue if a == "Start"]
    ends = [t for t, a in queue if a == "Complete"]
    totals = [b"00:09", b"01:12", b"00:09", b"00:09", b"03:00"]
    for start, end, total in zip(starts, ends, totals, strict=True):
        rows = [b for t, b in frames if start <= t < end]
        require(b"-"*67 + b" 00:00/" + total in rows[0], (start, rows[0]))
        require(any(b"="*67 in row for row in rows), (end, rows[-1]))
        print(f"PASS bar {total.decode()} from empty to full, {end-start:.3f}s")

    _, frames = capture(base / "longbar")
    require(b"Elapsed 00:00" in frames[0][1], "expected unknown duration")
    bars = [b for _, b in frames if b"/03:38" in b]
    require(b"01:05/03:38" in bars[0] and b"="*67 in bars[-1], "long OPL3 CCT")
    print("PASS long OPL3 CCT elapsed first, bar at 01:05/03:38, full on last second")


def browse(base):
    lines, frames = capture(base / "pages")
    names = [b"[..]", b"004_", b"009_", b"005_", b"[..]", b"004_"]
    for t, name in zip((129, 132, 134, 136, 138, 140), names, strict=True):
        buf = next(b for when, b in frames if t < when < t+1 and b">" in b)
        require(b">" + name in buf, (name, buf))
    require(sum(" Start " in s for s in lines if s.startswith("QUEUE ")) == 1, "restart")
    print("PASS Browse edge and page selection, single start")
    lines, frames = capture(base / "SEEK26-big")
    results = [s.split() for s in lines if s.startswith("RESULT ")]
    key = next(float(r[1]) for r in results if r[2] == "input")
    full = next(t for t, b in frames if b"004_love.vgm" in b)
    done = next(float(r[1]) for r in results if r[2] == "paint" and float(r[1]) > full)
    entries = sum(r[2] == "entry" and float(r[1]) < 132 for r in results)
    require(0 < done-key < 0.5 and entries <= 6, (done-key, entries))
    print(f"PASS Browse first five names in {done-key:.3f}s from input, {entries} entries cached")


def hardware(base):
    for name in ("bad", "bad3"):
        lines, frames = capture(base / name)
        queue = [s.split() for s in lines if s.startswith("QUEUE ")]
        starts = [float(r[1]) for r in queue if r[2] == "Start"]
        require(len(starts) == 1 and starts[0] > 140, name)
        require(any(b"BEASTBUSTERS" in b and b"/00:27" in b for _, b in frames), name)
        print(f"PASS {name} no OPL start, PSG restart with 27s bar")
    _, frames = capture(base / "reject")
    for key in (134, 140):
        require(any(key < t < key+1 and b"Cannot open" in b for t, b in frames), key)
    [(_, _, playing)] = songs(base / "reject", "psg")
    _, _, reference = next(songs(base / "ref-psg", "psg"))
    require(playing == reference, "PSG changed during rejection")
    print(f"PASS both OPL CCT selections rejected in Browse, {len(playing)} PSG writes unchanged")
    for name in ("echo-base", "echo-both"):
        lines, _ = capture(base / name)
        reads = [s.split() for s in lines if s.startswith("ECHO ")]
        for port in ("ff41", "ff5f"):
            pairs = [(v, r) for _, a, _, v, r in reads if a == port]
            require(pairs, (name, port))
            matches = sum(v == r for v, r in pairs)
            nonzero = sum(r != "00" for _, r in pairs)
            print(f"OBSERVED {name} {port} matches {matches}/{len(pairs)}, nonzero reads {nonzero}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path)
    root = parser.parse_args().captures
    schedules = Path(__file__).resolve().parents[1] / "mame"
    for run, suffix in (("SEEK26-trial", ""), ("pages", "-pages"),
                        ("duration", "-duration"), ("reject", "-reject")):
        require((root / run / "tasks.lua").read_bytes() ==
                (schedules / f"eou-seek{suffix}.lua").read_bytes(), (run, "wrong schedule"))
    hardware(root)
    progress(root)
    browse(root)
    compare(root, "SEEK26-trial", "ref", "opl")
    compare(root, "SEEK26-opl", "SEEK26-refopl", "opl")
    compare(root, "acid", "acidref", "opl")
    for kind in ("psg", "ay", "gmc"):
        compare(root, "seek-" + kind, "ref-" + kind, "psg" if kind == "ay" else kind)

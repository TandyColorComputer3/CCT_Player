"""Check the CoWin write stream across a natural song transition."""
import argparse
from pathlib import Path


def require(ok, why):
    if not ok:
        raise ValueError(why)


def check(root, schedule, title, width=79):
    task = Path(__file__).resolve().parents[1] / "mame" / f"eou-hold-{schedule}.lua"
    require((root / "tasks.lua").read_bytes() == task.read_bytes(), "wrong schedule")
    log = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in log, "incomplete capture")
    for stem in ("irq", "map", "svc", "dat"):
        before = (root / ("before." + stem)).read_bytes()
        require(before and before == (root / ("final." + stem)).read_bytes(), stem)
    for stem in ("startup", "os9boot"):
        require((root / (stem + ".before")).read_bytes() ==
                (root / (stem + ".after")).read_bytes(), stem)
    queue = [s.split() for s in log if s.startswith("QUEUE ")]
    require(not any(q[2] == "Starved" for q in queue), "starvation")
    end = next(float(q[1]) for q in queue if q[2] == "Complete")
    starts = [float(q[1]) for q in queue if q[2] == "Start" and float(q[1]) > end]
    frames = [(float(s.split()[1]), bytes.fromhex(s.split()[2]))
              for s in log if s.startswith("FRAME")]
    require(frames[-1][1] == b"\x05!", "cursor not restored")
    if schedule == "failure":
        require(not starts and any(b"absent.vgm" in buf for _, buf in frames),
                "expected a missing successor")
        print("PASS missing successor, no second start, cursor restored")
        return
    require(len(starts) == 1, "expected one successor")
    start = starts[0]
    require(b"=" in [buf for t, buf in frames if t < end][-1], "old progress lost")
    t, buf = next((t, buf) for t, buf in frames if t >= end)
    require(start <= t < start + 0.1, "blank frame during load or late update")
    # A separate fourth Next row can be retired after writing the new rows.
    body = buf.removesuffix(b"\n\r\x03\t").lstrip(b"\t").removeprefix(b"\r")
    rows = body.split(b"\n\r")
    require(body.startswith(title) and b"00:00" in body and b"Next:" not in body,
            "missing title, clock or stale successor")
    require(len(rows) == (1 if root.name == "small32-1" else 3), "partial frame")
    require(all(len(row) == width and row.isascii() and row.decode().isprintable()
                for row in rows), "erase, cursor change or unpadded row")
    print(f"PASS {root.name} held {start-end:.3f} s, one replacement frame "
          f"{1000*(t-start):.1f} ms after Start")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path)
    base = parser.parse_args().captures
    check(base / "handoff", "handoff", b"Pairs.vgm")
    check(base / "switchmain", "hold", b"Dense.vgm")
    for area in ("32-6", "40-4", "32-1"):
        check(base / ("small" + area), "small", b"Star.vgm", int(area[:2])-1)
    check(base / "missing", "failure", None)

"""Check persistent Browse using the two stock EOU schedules and frame taps."""
import argparse
from pathlib import Path
from runpy import run_path

here = Path(__file__).resolve().parent
panel = run_path(str(here / "check-eou-panel.py"))
require = panel["require"]


def check(root, scroll):
    schedule = "eou-stay-scroll.lua" if scroll else "eou-stay.lua"
    require((root / "tasks.lua").read_bytes() == (here.parent / "mame" / schedule).read_bytes(),
            "wrong schedule")
    lines = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in lines, "incomplete capture")
    for stem in ("irq", "map", "svc", "dat"):
        before = (root / ("before." + stem)).read_bytes()
        require(before and before == (root / ("final." + stem)).read_bytes(), stem)
    for name in ("startup", "os9boot"):
        require((root / (name + ".before")).read_bytes() ==
                (root / (name + ".after")).read_bytes(), name)
    for name, copy in (("cctplay", "readback"), ("cctsound", "driver-back")):
        require((root / name).read_bytes() == (root / copy).read_bytes(), name)
    snapshots = {s.split()[2]: s for s in lines if "SNAPSHOT" in s}
    for name in ("idle", "after"):
        require(all("=" + job in snapshots[name] for job in ("gshell", "gcalc", "GCal")),
                "missing desktop process")
    require("=cctplay" in snapshots["idle"] and "=cctplay" not in snapshots["after"],
            "wrong process lifetime")
    keys = [int(s.split()[1]) for s in lines if s.startswith("KEY")]
    expected = ([98, 8] + [10] * 6 + [12] * 6 + [113] if scroll else
                [113, 98, 98, 10, 9, 10, 13, 12, 13, 10, 13, 113, 98, 98, 113, 115])
    require(keys == expected, "unexpected keys")
    frames = [(float(t), bytes.fromhex(buf)) for tag, t, buf in
              (s.split() for s in lines if s.startswith("FRAME"))]
    require(sum(buf.startswith(b"\x05 ") for _, buf in frames) == 1 and
            [buf for _, buf in frames if b"\x05!" in buf] == [b"\x05!"], "cursor lifetime")
    # Ignore the switch into Browse and the final quit prompt.
    middle = [buf for t, buf in frames if (133 if not scroll else 132) < t < (169 if scroll else 172)]
    require(all(b"\x03" not in buf and b"\x0c" not in buf for buf in middle), "erased a row")
    moves = [buf for buf in middle if b"\x06" in buf]
    marks = [buf for buf in moves if b"\x20\x08" in buf]
    require(marks and all(bytes(c for c in buf if c >= 32) == b" >" for buf in marks),
            "marker movement rewrote text")
    require(any(b"Stopped" in buf for buf in middle), "missing idle view")
    if scroll:
        require(len(moves) > len(marks) and all(b" | " not in buf for buf in moves),
                "expected scroll limited to file names")
    else:
        require(any(b"Moon.vgm" in buf and b">Moon.vgm" in buf and b"Stopped" in buf
                    for buf in middle), "lost selection at EOF")
        require(any(b"Neon.vgm" in buf and b">Neon.vgm" in buf
                    for t, buf in frames if 174 < t < 178), "Q B lost Browse")
        require(any(b"B Back" in buf and b"S Stop" in buf for _, buf in frames), "prompt")

    queue = [s.split() for s in lines if s.startswith("QUEUE ")]
    starts = [float(q[1]) for q in queue if q[2] == "Start"]
    require(len(starts) == (2 if scroll else 3) and
            sum(q[2] == "Term" for q in queue) == 1 and
            not any(q[2] == "Starved" for q in queue), "unexpected session or starvation")
    counts = []
    for i, start in enumerate(starts):
        end, reason = next((float(r[1]), r[2]) for r in queue
                           if float(r[1]) > start and r[2] in ("Complete", "Stop"))
        score = panel["notes"](root.parent / "single" if i == 1 else root / "long")
        got = [write for _, write in panel["capture"](root, start, end)]
        if not scroll and i != 1:
            require(reason == "Stop" and 0 < len(got) < len(score), "expected change or stop")
            score = score[:len(got)]
        else:
            require(reason == "Complete", "early end")
        require(got == score, "incorrect register sequence")
        counts.append(len(got))
    print(f"PASS {root.name}  {counts} ordered writes, {len(marks)} marker moves, "
          f"{len(moves)-len(marks)} list scrolls, idle view and cleanup")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stay", type=Path)
    parser.add_argument("scroll", type=Path)
    args = parser.parse_args()
    check(args.stay, False)
    check(args.scroll, True)

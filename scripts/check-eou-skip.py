"""Check main-player arrows against keyboard, frame and OPL bus captures."""
import argparse
from pathlib import Path
from runpy import run_path

from coco_opl_format import parse_vgm

here = Path(__file__).resolve().parent
gates = run_path(str(here / "check-eou-gates.py"))
require = gates["require"]


def check(root, middle):
    schedule = "eou-skip-middle.lua" if middle else "eou-skip.lua"
    require((root / "tasks.lua").read_bytes() == (here.parent / "mame" / schedule).read_bytes(),
            "wrong schedule")
    lines = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in lines, "incomplete capture")
    for stem in ("irq", "map", "svc", "dat"):
        before = (root / ("before." + stem)).read_bytes()
        require(before and before == (root / ("final." + stem)).read_bytes(), stem)
    for stem in ("startup", "os9boot"):
        require((root / (stem + ".before")).read_bytes() ==
                (root / (stem + ".after")).read_bytes(), stem)
    keys = [int(s.split()[1]) for s in lines if s.startswith("KEY")]
    expected = ([9, 9, 8, 8, 98, 10, 9, 10, 13, 98, 9, 8, 113, 102] if middle else
                [8, 9, 9, 8, 9, 9, 8, 98, 10, 10, 13, 98, 8, 9, 9, 8, 113, 115])
    require(keys == expected, "unexpected keys")
    queue = [s.split() for s in lines if s.startswith("QUEUE ")]
    require(not any(q[2] == "Starved" for q in queue), "starvation")
    require(sum(q[2] == "Term" for q in queue) == (1 if middle else 2), "session lifetime")
    starts = [float(q[1]) for q in queue if q[2] == "Start"]
    frames = [(float(s.split()[1]), bytes.fromhex(s.split()[2]))
              for s in lines if s.startswith("FRAME")]
    names = ("Solo Pairs Last Pairs Solo Pairs Last Pairs" if middle else
             "Solo Pairs Solo Pairs Solo Solo Dense Solo").split()
    counts = []
    for i, (start, name) in enumerate(zip(starts, names, strict=True)):
        end, reason = next((float(r[1]), r[2]) for r in queue
                           if float(r[1]) > start and r[2] in ("Complete", "Stop"))
        title = (name + ".vgm").encode()
        song = "Solo" if name == "Last" else name
        score = [e[1:] for e in parse_vgm(root.parent / (song + ".vgm"))["events"]]
        got = [w for _, w in gates["capture"](root, start, end)]
        if i == (7 if middle else 3):
            require(reason == "Complete" and got == score, "expected natural completion")
        else:
            require(reason == "Stop" and 0 < len(got) < len(score)
                    and got == score[:len(got)], name)
        counts.append(len(got))
        first = next(buf for t, buf in frames if start <= t < end)
        require(first.lstrip(b"\x05 \t\r").startswith(title), "wrong title")
        if i in ((1, 2, 3, 4, 6, 7) if middle else (1, 2, 3, 6, 7)):
            require(not any(previous_end < t < start for t, _ in frames)
                    and not any(c in first for c in (3, 5, 12)), "blanked during skip")
        previous_end = end
    print(f"PASS {root.name} {len(keys)} keys, {' '.join(names)}, {counts} ordered writes, cleanup")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path)
    base = parser.parse_args().captures
    check(base / "move", False)
    check(base / "middle", True)

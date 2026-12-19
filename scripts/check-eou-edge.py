"""Check the EDGE26 display frames and actual OPL traffic from stock EOU captures."""
import argparse
from pathlib import Path
from runpy import run_path

from coco_opl_format import parse_vgm

here = Path(__file__).resolve().parent
gates = run_path(str(here / "check-eou-gates.py"))
require = gates["require"]
notes = run_path(str(here / "check-eou-panel.py"))["notes"]


def check(root, schedule, songs):
    task = here.parent / "mame" / f"eou-edge-{schedule}.lua"
    require((root / "tasks.lua").read_bytes() == task.read_bytes(), "wrong schedule")
    lines = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in lines, "missing capture end")
    for stem in ("irq", "map", "svc", "dat", "startup", "os9boot"):
        if stem in ("startup", "os9boot"):
            before, after = stem + ".before", stem + ".after"
        else:
            before, after = "before." + stem, "final." + stem
        data = (root / before).read_bytes()
        require(data and data == (root / after).read_bytes(), stem)
    queue = [s.split() for s in lines if s.startswith("QUEUE ")]
    starts = [float(q[1]) for q in queue if q[2] == "Start"]
    require(not any(q[2] == "Starved" for q in queue), "starvation")
    counts = []
    for start, name in zip(starts, songs, strict=True):
        end, reason = next((float(r[1]), r[2]) for r in queue
                           if float(r[1]) > start and r[2] in ("Complete", "Stop"))
        # A trailing * marks an intentional interruption by Enter or Q S.
        if schedule == "early":
            score = notes(root / "long" if name == "short" else root.parent / "single")
        else:
            path = root.parent / (name.rstrip("*") + ".vgm")
            score = [e[1:] for e in parse_vgm(path)["events"]]
        got = [write for _, write in gates["capture"](root, start, end)]
        if name.endswith("*"):
            require(reason == "Stop" and 0 < len(got) < len(score), name)
            score = score[:len(got)]
        else:
            require(reason == "Complete", name)
        require(got == score, "wrong register sequence")
        counts.append(len(got))
    frames = [bytes.fromhex(s.split()[2]) for s in lines if s.startswith("FRAME")]
    output = b"".join(frames)
    require(all(key not in output for key in (b"Auto", b"Enter Open", b"Left Up")), "old hints")
    if schedule == "wall":
        require(b"Next: Pairs.vgm" in output, "playlist")
        require(b"=" * 67 + b" 00:23/00:24" in output, "player bar")
        require(b"00:08\n\r" + b"=" * 37 in output, "browse bar")
    elif schedule == "folder":
        require(b"Next: Dense.vgm" in output, "folder successor")
        require(any(b"Dense.vgm " in buf.split(b" | ")[0] and b"/Music/Demos" in buf
                    for buf in frames), "browse changed folder order")
    elif schedule == "mixed":
        require(b"Next: Last.vgm" in output, "failed to skip notes or subfolder")
        require(any(b"Last.vgm" in buf and b"Stopped" in buf and b">Pairs.vgm" in buf
                    for buf in frames), "lost idle selection")
        require(any(len(rows := buf.split(b" | ")) == 7 and
                    all(row.split(b"\n")[0].strip() for row in rows[2:]) for buf in frames),
                "missing fifth filename")
    elif schedule == "final":
        require(b"Next: Last.vgm" in output and any(
            s.startswith("JOBS") and start < float(s.split()[1]) < end and
            "=dir" in s and "(0)=cctplay" in s for s in lines), "finish lifetime")
    elif schedule == "early":
        require(b"=" * 67 + b" 00:00/00:01" in output, "one second")
        require(b"=" * 67 + b" 00:12/00:12" in output, "completion fallback")
    print(f"PASS {schedule} frames and cleanup, {counts} ordered writes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path)
    base = parser.parse_args().captures
    check(base / "wall", "wall", ["Solo", "Pairs"])
    check(base / "folder3", "folder", ["Solo*", "Solo", "Dense*"])
    check(base / "mixed", "mixed", ["Solo*", "Pairs", "Solo"])
    check(base / "final", "final", ["Solo*", "Pairs"])
    check(base / "short", "early", ["short", "single"])

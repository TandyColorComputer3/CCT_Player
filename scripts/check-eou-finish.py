"""Check Q F with the short playlist and the disk-first dense playlist.

The observer logs PanelAnswer as 'key', I$Write buffers as FRAME and
processes as PID(parent)=module. Inspect the Shell screenshots separately.
"""
import argparse
import re
from pathlib import Path
from runpy import run_path

from coco_opl_format import parse_vgm

here = Path(__file__).resolve().parent
panel = run_path(str(here / "check-eou-panel.py"))
launch = run_path(str(here / "check-eou-launch.py"))
refills = run_path(str(here / "check-eou-refills.py"))
require = panel["require"]


def check(root, loaded):
    schedule = "eou-finish-loaded.lua" if loaded else "eou-finish.lua"
    require((root / "tasks.lua").read_bytes() == (here.parent / "mame" / schedule).read_bytes(),
            "unexpected key schedule")
    lines = (root / "run.log").read_text().splitlines()
    require("COMPLETE" in lines, "incomplete observer run")
    if loaded:
        launch["check"](root)
    for name in ("map", "irq", "dat", "svc"):
        before = (root / ("before." + name)).read_bytes()
        require(before and before == (root / ("final." + name)).read_bytes(), name)
    for name in ("startup", "os9boot"):
        require((root / (name + ".before")).read_bytes() ==
                (root / (name + ".after")).read_bytes(), name)
    for name, copy in (("cctplay", "readback"), ("cctsound", "driver-back")):
        require((root / name).read_bytes() == (root / copy).read_bytes(), name)

    snapshots = {s.split()[2]: s for s in lines if "SNAPSHOT" in s}
    for name in ("quit", "prompt", "during", "after", "replay"):
        require(all("=" + job in snapshots[name] for job in ("gshell", "gcalc", "GCal")),
                "desktop changed")
    players = re.findall(r"(\d+)\((\d+)\)=cctplay", snapshots["quit"])
    require(len(players) == 2, "missing launcher or worker")
    launcher, shell = players[0]
    worker, parent = players[1]
    require(parent == launcher and shell != "0", "wrong parent")
    detached = f"{worker}(0)=cctplay"
    for name in ("prompt", "during"):
        require(detached in snapshots[name] and snapshots[name].count("=cctplay") == 1,
                "Shell still waiting or worker gone")
    require("=cctplay" not in snapshots["after"], "worker still present")
    require([s.split()[1] for s in lines if s.startswith("KEY")] == ["113", "102"],
            "expected Q followed by F")
    answer, = [float(s.split()[1]) for s in lines if s.startswith("RESULT ") and " key " in s]
    jobs = [(float(s.split()[1]), s) for s in lines if s.startswith("JOBS")]
    released = next(t for t, s in jobs if t > answer and detached in s)
    listing = next(t for t, s in jobs if t > released and detached in s and f"({shell})=dir" in s)
    queue = [s.split() for s in lines if s.startswith("QUEUE ")]
    phases = [r for r in queue if r[2] in ("Start", "Complete", "Term", "Starved")]
    require([r[2] for r in phases] == ["Start", "Complete", "Term"] * 2,
            "expected current track and explicit replay only")
    start, end, term, replay, done, _ = (float(r[1]) for r in phases)
    require(start < answer < released < listing < end < term < float(snapshots["after"].split()[0])
            < replay < done, "wrong lifetime")
    frames = [s.split() for s in lines if s.startswith("FRAME")]
    require(any(answer < float(f[1]) < released and f[2] == "0521" for f in frames),
            "missing cursor restore")
    require(not any(released < float(f[1]) < term for f in frames), "late panel output")

    song = root / "long"
    if loaded:
        require(song.read_bytes() == refills["fixture"](6), "wrong dense fixture")
        score = [e[1:] for e in parse_vgm(song)["events"]]
        require(abs(end - start - 360) < 0.1, "wrong duration")
    else:
        score = panel["notes"](song)
    writes = list(panel["capture"](root, start, end))
    require([w for _, w in writes] == score, "register sequence changed")
    require([w for _, w in panel["capture"](root, replay, done)] ==
            panel["notes"](root.parent / "single"), "incorrect replay")
    later = sum(t > released for t, _ in writes)
    blocks = sum(r[2] == "Published" and released < float(r[1]) < end for r in queue)
    require(later and (blocks or not loaded), "no continued output or refills")
    print(f"PASS {root.name}  F handler to launcher exit {released-answer:.3f} s, "
          f"DIR ran with {end-listing:.3f} s left, {later}/{len(score)} writes "
          f"and {blocks} publications after exit, replay and cleanup verified")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("short", type=Path)
    parser.add_argument("loaded", type=Path)
    args = parser.parse_args()
    check(args.short, False)
    check(args.loaded, True)

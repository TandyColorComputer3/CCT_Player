"""Check a stock EOU widget run, including any fresh launch. Inspect screenshots separately."""
import argparse
import csv
import json
import re
import subprocess
import sys
from pathlib import Path


def require(condition, reason):
    if not condition:
        raise SystemExit(f"FAIL: {reason}")


def capture(name, suffix):
    return (run / f"{name}.{suffix}").read_bytes()


def check_directory(data):
    # Ignore the post-playback dir. Match the directory child to its Shell's
    # process allocation and confirm it received its own pages as well.
    for line in log.splitlines():
        if not all(token in line for token in ("=cctopl", "=gshell", "=gcalc", "=GCal", "=dir")):
            continue
        match = re.search(r" (\d+)\(([1-9]\d*)\)=dir\b", line)
        time = float(line.split()[0])
        if match and data["first_write"] < time < data["last_write"]:
            break
    else:
        raise SystemExit("FAIL: no directory process with both widgets during source writes")
    child, parent = match.groups()
    requests = [r for r in allocations if abs(float(r["time"]) - time) < 1]
    require(any(r["pid"] == parent and r["requested"] == "512" for r in requests),
            "missing process descriptor request")
    require(any(r["pid"] == child for r in requests), "missing directory allocations")
    print(f"dir PID {child} at {time:.3f} s")


def check_track(start, stop, snapshot, directory):
    # Each launch must stand on its own, including mute and the real clock
    # service. A successful first track cannot cover a failed second open.
    data = json.loads(subprocess.check_output([
        sys.executable, Path(__file__).with_name("analyze-opl-bus-prefix.py"),
        "--single-track", "--after", str(start), "--before", str(stop),
        *(["--stock-mpi"] if args.timing else []), args.track, run / "bus.csv"]))
    if args.timing:
        with (run / "service.csv").open() as stream:
            ticks = [float(r["time"]) for r in csv.DictReader(stream)
                     if start <= float(r["time"]) < stop]
        require(len(ticks) >= 2, "no callback intervals")
        gap = max(b-a for a, b in zip(ticks, ticks[1:]))
        interval = "longest callback interval including rests" if quiet else "largest callback gap"
        print(f"{snapshot} peak from first write {data['max_relative_lateness_ms']:.2f} ms, "
              f"{interval} {gap*1000:.2f} ms, "
              f"last write to mute {data['last_write_to_mute_ms']:.2f} ms")
        if "first_melodic_key" in data:
            print(f"From first key-on p95 {data['key_relative_p95_ms']:.2f} ms, "
                  f"peak {data['key_relative_max_ms']:.2f} ms, "
                  f"end drift {data['key_relative_endpoint_ms']:+.2f} ms")
        print(f"{data['mpi_pairs']} MPI pairs, minimum address/data and data/restore "
              f"{data['min_address_data_us']:.2f} / {data['min_data_restore_us']:.2f} us")
    if directory:
        check_directory(data)
    before = capture("before", "svc")
    active = capture(snapshot, "svc")
    changed = {i for i, (x, y) in enumerate(zip(before, active)) if x != y}
    require(len(active) == len(before) == 512 and changed <= {252, 253, 508, 509},
            "unexpected service table change")
    require(before[252:254] == before[508:510] == bytes(2), "$7E already occupied")
    require(active[252:254] == active[508:510] != bytes(2), "inconsistent $7E registration")
    require(capture(snapshot, "irq") != capture("before", "irq"), "no live IRQ registration")
    if fresh:
        entries = [int(entry) for t, entry in re.findall(
            r"([\d.]+)\s+PAGED base/entry/bytes\s+\d+\s+(\d+)", log)
            if start <= float(t) < data["first_write"]]
        require(entries == [int.from_bytes(active[252:254], "big")], "unverified service copy")
        ends = [(state, underruns) for t, state, underruns in re.findall(
            r"([\d.]+)\s+END state/budgets/underruns\s+(\d+)\s+\d+\s+(\d+)", log)
            if data["last_write"] <= float(t) < stop]
        require(ends == [("2", "0")], "missing clean completion in launch window")
    print(f"{snapshot} capture matched {data['matched_prefix']} writes")


def check_restart():
    snapshots = {name: (float(t), tasks) for t, name, tasks in re.findall(
        r"([\d.]+)\tSNAPSHOT\t(\S+)\t([^\n]*)", log)}
    require({"calendar", "before-replay", "replay", "final"} <= snapshots.keys(),
            "missing restart observations")
    split, idle = snapshots["before-replay"]
    commands = re.findall(r"([\d.]+)\s+COMMAND\s+/h1/ownerprobe ([dw]) o /h1/song", log)
    require(len(commands) in (1, 2), "unexpected command sequence")
    require(float(commands[-1][0]) == split, "missing fresh command after teardown")
    if args.fresh:
        require(len(commands) == 2, "expected two independent commands")
    opens = re.findall(r"OPEN pid/error\s+\d+\s+(\d+)", log)
    require(opens == ["0"] * len(commands), f"I$Open results {opens}")
    for task in ("gshell", "gcalc", "GCal"):
        identity = re.search(rf"\b\d+\(\d+\)={task}\b", idle)
        require(identity, f"{task} missing before fresh launch")
        for name in ("calendar", "replay", "final"):
            require(identity.group() in snapshots[name][1].split(), f"{task} changed at {name}")
    for name in ("before-replay", "final"):
        require(not re.search(r"=(ownerprobe|cctopl)\b", snapshots[name][1]),
                f"player still running at {name}")
        for suffix in ("svc", "irq", "dat"):
            require(capture(name, suffix) == capture("before", suffix),
                    f"{suffix} did not return to baseline at {name}")
    require(capture("before-replay", "map") == capture("final", "map"),
            "system pages, physical blocks or MMU changed on restart")
    require("=cctopl" in snapshots["replay"][1], "worker missing during replay")
    if len(commands) == 2:
        check_track(args.after, split, "calendar", True)
    check_track(split, float("inf"), "replay", commands[-1][1] == "d")


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("track", type=Path)
parser.add_argument("run", type=Path)
parser.add_argument("--after", type=float, default=0, help="76 for a parity warmup")
parser.add_argument("--fresh", action="store_true", help="require two independent launches")
parser.add_argument("--timing", action="store_true", help="check low placement, IRQ and MPI timing")
parser.add_argument("--stock", type=Path, default=Path("emulator/images/63EMU.DSK"))
args = parser.parse_args()
run = args.run
log = (run / "run.log").read_text()
require("OWNER CAPTURE COMPLETE" in log, "partial capture")
require((run / "boot.dsk").read_bytes() == args.stock.read_bytes(), "boot disk changed")
require(capture("startup", "before") == capture("startup", "after"), "startup changed")
with (run / "alloc.csv").open() as stream:
    allocations = list(csv.DictReader(stream))
for row in allocations:
    require(int(row["error"]) == 0, f"allocator returned {row['error']} at {row['time']} s")
require("PAGED base/entry/bytes" in log, "no matching service code observed")
require(re.search(r"COPIES/errors\s+[1-9]\d*\s+0\b", log), "mapping check failed")
ends = re.findall(r"END state/budgets/underruns\s+(\d+)\s+\d+\s+(\d+)", log)
require(ends and all(e == ("2", "0") for e in ends), "missing completion or underrun")
for suffix in ("svc", "irq"):
    require(capture("before", suffix) == capture("final", suffix), f"{suffix} left installed")
if args.timing:
    listing = (run / "oplstream.lst").read_text()
    quiet = "[ G] OPL_ArmQuiet " in listing
    if quiet:
        # The maximum time between callbacks includes intentional rests.
        # Check all serviced ticks independently against the armed packet.
        subprocess.run([sys.executable, Path(__file__).with_name("check-opl-polling.py"), run],
                       check=True)
    layout = re.findall(r"PAGED base/entry/bytes\s+(\d+)\s+\d+\s+(\d+)", log)
    require(layout and all(9*256 < int(size) <= 10*256 and
                           0x2000 <= int(base) <= 0x4000-10*256 for base, size in layout),
            "expected ten pages inside slot 1")
    timing = re.search(r"IRQ count/max running ms/max terminal ms\s+(\d+)\s+([\d.]+)\s+([\d.]+)", log)
    stats = re.search(r"IRQ unmasked entries/seconds/peak running pairs/total running pairs"
                      r"\s+(\d+)\s+([\d.]+)\s+(\d+)\s+(\d+)", log)
    require(timing and stats and stats[1] == "0", "missing or unmasked IRQ observations")
    budget = re.search(r"\[SG\] IRQ_BUDGET\s+([0-9A-F]+)", listing)
    require(budget and 0 < int(stats[3]) <= int(budget[1], 16), "IRQ exceeded write cap")
    require(0 < float(timing[2]) <= 2.73 and 0 < float(timing[3]) <= 3.85,
            "running or terminal callback exceeded the measured control envelope")
    print(f"{timing[1]} callbacks, {stats[3]} peak running pairs, "
          f"{float(timing[2]):.3f} / {float(timing[3]):.3f} ms peak running / terminal")
fresh = args.fresh or (run / "before-replay.map").exists()
if fresh:
    check_restart()
else:
    check_track(args.after, float("inf"), "calendar", True)
print("PASS for recorded checks. Inspect calendar.png and the directory screenshots separately.")

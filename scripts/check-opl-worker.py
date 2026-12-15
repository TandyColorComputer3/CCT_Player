"""Pair paged OPL worker polls with actual user F$Sleep requests in MAME."""
import argparse
import csv
import re
from pathlib import Path
from statistics import median


def check(run, stopped):
    def require(ok, reason):
        if not ok:
            raise SystemExit(f"FAIL — {run} — {reason}")

    log = (run / "run.log").read_text()
    require("OWNER CAPTURE COMPLETE" in log and "LUA ERROR" not in log, "incomplete probe")
    ends = re.findall(r"END state/budgets/underruns\s+(\d+)\s+\d+\s+(\d+)", log)
    require(bool(ends) != stopped and all(e == ("2", "0") for e in ends), "termination or underrun")
    worker = (run / "cctopl.lst").read_text()
    driver = (run / "oplstream.lst").read_text()
    park = "[ G] OPL_WorkerWait " in worker
    require("[ G] OPL_ArmQuiet " in driver and park == ("[SG] OPL_WORKER_WAIT " in driver),
            "expected matched quiet worker and driver")

    elapsed = {"retry": [], "drain": []}
    assists = done = aged = extended = 0
    last = 0
    with (run / "worker.csv").open() as stream:
        rows = csv.DictReader(stream)

        def take(event, allow_abort=False):
            nonlocal last
            row = next(rows, None)
            # A signal can wake the worker directly at the abortFlag
            # test. Only a stopped trace may end at this instruction.
            if row is None and allow_abort:
                return None
            require(row and row["event"] == event and row["pid"] == entry["pid"],
                    f"expected {event} for PID {entry['pid']} after {last}")
            require(float(row["time"]) >= last, "time reversal")
            last = float(row["time"])
            return row

        for entry in rows:
            start = float(entry["time"])
            leg = entry["event"].removesuffix("_entry")
            require(start >= last and leg in elapsed and entry["event"] == leg + "_entry",
                    f"expected poll entry at {start}")
            last = start
            if leg == "drain" and not park:
                take("assist")
                assists += 1
            status = take("full" if leg == "retry" else "drain",
                          allow_abort=stopped and park and leg == "drain")
            if status is None:
                break
            if status["state"] == "2":
                require(leg == "drain" and status["count"] == "0", "unexpected EOF")
                done += 1
                continue
            require(status["state"] == "1", f"bad status at {last}")
            remaining = int(status["remaining"])
            expected = min(5, max(2, remaining - 3)) if park else 2
            sleep = take(leg + "_sleep")
            require(int(sleep["x"]) == expected, f"expected X={expected} at {last}")
            live = int(sleep["remaining"])
            aged += live != remaining
            if expected > 2:
                extended += 1
                require(sleep["deferred"] == "0" and live >= expected - 1,
                        f"long wait would pass pending work at {last}")
            # Elapsed emulated time includes intervening IRQs and scheduling.
            elapsed[leg].append(last - start)

    sleeps = sum(map(len, elapsed.values()))
    require(sleeps and done == len(ends), "missing sleeps or completion snapshots")
    print(f"{run} — {sleeps} sleeps ({extended} extended), {aged} changed counts, "
          f"{assists} explicit assists, {2*sleeps + done + assists} calls")
    for leg, times in elapsed.items():
        if times:
            print(f"{leg} {len(times)} polls to sleep, median {median(times)*1e6:.2f} us, "
                  f"elapsed {sum(times):.6f} s")


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("runs", type=Path, nargs="+")
parser.add_argument("--stopped", action="store_true", help="expect cancellation without EOF")
args = parser.parse_args()
for directory in args.runs:
    check(directory, args.stopped)

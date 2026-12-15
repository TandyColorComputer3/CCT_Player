"""Check active EOU Clock countdowns against queued deadlines and IRQ entries."""
import argparse
import csv
import re
from pathlib import Path


def require(ok, why):
    if not ok:
        raise SystemExit(f"FAIL — {why}")


def check(run, stopped):
    log = (run / "run.log").read_text()
    require("OWNER CAPTURE COMPLETE" in log and "LUA ERROR" not in log, "incomplete probe")
    require((run / "poll.csv").exists(), "use OWNER_POLL=1 or OWNER_QUIET=1")
    with (run / "poll.csv").open() as stream:
        records = list(csv.DictReader(stream))
    with (run / "service.csv").open() as stream:
        service = list(csv.DictReader(stream))
    # The host records a clock row at the end of dispatch using its entry
    # time. An arm inside the IRQ may therefore precede its row on disk.
    records.sort(key=lambda row: float(row["time"]))
    ends = [float(t) for t in re.findall(r"([\d.]+)\s+END state/budgets/underruns\s+2\s+\d+\s+0\b", log)]
    require((not ends and stopped) or (ends and not stopped), "check termination mode")
    remaining, tick, index, finished = 1, 0, 0, 0
    frames = polls = skipped = other_polls = 0
    dispatch = quiet = 0.0
    longest = 0
    active = armed = False
    last = None
    max_interval = 0
    for row in records:
        t = float(row["time"])
        if row["source"] != "clock":
            require(active and not armed and row["source"] in ("irq", "assist"),
                    f"unexpected countdown request at {t}")
            # tick is the next clock index. The request was made in the
            # preceding tick, either inside IRQ or by the masked helper.
            remaining = (int(row["deadline"]) - (tick - 1)) & 0xffff
            require(1 <= remaining < 0x8000, f"invalid deadline at {t}")
            longest = max(longest, remaining)
            armed = True
            continue

        cost = float(row["dispatch_us"])
        calls = int(row["polls"])
        require(cost > 0 and calls >= 0, f"invalid dispatch at {t}")
        end = t + cost / 1e6
        if active:
            require(0 < t - last < .04, f"clock trace discontinuity at {t}")
            max_interval = max(max_interval, t - last)
        active, last = True, t
        frames += 1
        polls += calls
        dispatch += cost
        require(int(row["remaining"]) == remaining and int(row["pending"]) == (remaining == 1),
                f"wrong countdown or pending flag at {t}")
        if remaining > 1:
            remaining -= 1
            skipped += 1
            other_polls += calls
            quiet += cost
        else:
            # Our successful IRQ clears carry. Clock must poll again.
            require(calls >= 2, f"missing poll or recheck at {t}")
            require(index < len(service), f"missing callback at {t}")
            entry = service[index]
            require(t <= float(entry["time"]) <= end and int(entry["tick"]) == tick,
                    f"wrong callback time or tick at {t}")
            index += 1
            armed = False
        tick = (tick + 1) & 0xffff
        if finished < len(ends) and t <= ends[finished] <= end:
            require(row["pending"] == "1", "completion without IRQ")
            finished += 1
            active, tick = False, 0
    require(index == len(service) > 0 and finished == len(ends) and active == stopped,
            "unmatched callbacks or incomplete termination")
    if stopped:
        require(remaining > 1, "stop did not interrupt a countdown")
    print(f"{run} — {frames} clocks, {index} callbacks, {polls} polls, "
          f"{dispatch/1e6:.6f} s VIRQ to AltIRQ, peak Clock interval {max_interval*1000:.3f} ms")
    if skipped:
        print(f"{skipped} quiet clocks averaging {quiet/skipped:.3f} us, {other_polls} other polls, "
              f"longest countdown {longest} ticks, remaining {remaining}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", nargs="+", type=Path)
    parser.add_argument("--stopped", action="store_true", help="expect cancellation during a rest")
    args = parser.parse_args()
    for run in args.runs:
        check(run, args.stopped)

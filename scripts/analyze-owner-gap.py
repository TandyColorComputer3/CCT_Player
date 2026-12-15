"""Follow a stock NTSC EOU widget switch from video through Clock to OPL."""
import argparse
import csv
from pathlib import Path


def require(condition, reason):
    if not condition:
        raise SystemExit(f"FAIL — {reason}")


def rows(path):
    with path.open() as stream:
        for row in csv.DictReader(stream):
            row["time"] = float(row["time"])
            yield row


def events(trace, name):
    return [r for r in trace if r["event"] == name]


def one(trace, name):
    found = events(trace, name)
    require(len(found) == 1, f"expected one {name}, found {len(found)}")
    return found[0]


def ms(a, b):
    return (b["time"] - a["time"]) * 1000


def analyze(run, idle):
    require((run / "gap.csv").is_file(), f"missing {run}/gap.csv, run widgets with OWNER_GAP=1")
    log = (run / "run.log").read_text()
    require("OWNER CAPTURE COMPLETE" in log, "partial capture")
    require(("PAGED base/entry/bytes" in log) != idle, "check playback mode or --idle")
    require(any("window48" in s and "=gcalc" in s and "=GCal" in s for s in log.splitlines()),
            "missing widget processes")
    trace = list(rows(run / "gap.csv"))
    # For deadline-driven playback, a Clock entry need only deliver the
    # player when its own packet expires. Keep the every-tick control strict.
    quiet = not idle and "[ G] OPL_ArmQuiet " in (run / "oplstream.lst").read_text()
    if quiet:
        require((run / "poll.csv").is_file(), "missing countdown trace")
        countdown = {r["time"]: r for r in rows(run / "poll.csv") if r["source"] == "clock"}
    clock = int(one(trace, "clock")["value"])
    require(0 < int(one(trace, "max_ns")["value"]) <= 10000, "invalid sample interval")
    require(all(ms(a, b) >= 0 for a, b in zip(trace, trace[1:])), "time went backwards")
    clear, switch = one(trace, "clear"), one(trace, "ff99")
    require(one(trace, "grfdrv")["time"] == switch["time"] and
            one(trace, "ff98")["mode"] == "80" and switch["mode"] == "04" and
            0 < ms(clear, switch) < 200 and switch["res"] == "3d" and
            int(switch["value"]) == 0x75, "unverified graphics to text switch")
    require(all(int(r["value"]) & 8 for r in events(trace, "ff92")) and
            all(int(r["value"]) & 0x20 for r in events(trace, "ff90")),
            "VBORD source or IRQ master disabled")

    # Ignore partial frames at either end. Retrace at line 243 precedes
    # any possible later bottom border in MAME's NTSC scanline routine.
    tops = [i for i, r in enumerate(trace) if r["event"] == "zone" and r["zone"] == "0"]
    require(len(tops) >= 58, "too few complete frames")
    require(tops[0] < trace.index(switch) < tops[-1], "switch outside complete frames")
    frames = [trace[a:b] for a, b in zip(tops, tops[1:])]
    missed = 0
    for frame, end in zip(frames, tops[1:]):
        require(16.67 < ms(frame[0], trace[end]) < 16.71, "missing frame boundary")
        zones = events(frame, "zone")
        sequence = "".join(r["zone"] for r in zones)
        require(sequence in ("01234", "0134") and zones[-2]["line"] == "243",
                f"unexpected video sequence {sequence}")
        border = "2" in sequence
        if not border:
            require(switch in frame, "missing border outside the switch")
            missed += 1
        if switch in frame:
            body = int(zones[1]["line"])
            require(switch["zone"] in ("0", "1") and border == (body + 225 < 243)
                    and (not border or int(zones[2]["line"]) == body + 225),
                    "border disagrees with geometry")
            print(f"{run} — CLEAR {clear['time']:.6f} s, $FF99 line {switch['line']}, "
                  f"body starts at {body}, zones {sequence}")
        acks = [r for r in events(frame, "ack") if int(r["value"]) & 8]
        virqs = events(frame, "virq")
        players = events(frame, "player")
        require(len(acks) == len(virqs) == int(border), "border/Clock mismatch")
        due = border and not idle
        if quiet and border:
            t = virqs[0]["time"]
            require(t in countdown and int(countdown[t]["remaining"]) > 0, "missing VIRQ countdown")
            due = int(countdown[t]["remaining"]) == 1
        require(len(players) == int(due), "VIRQ/player mismatch")
        if border:
            require(int(acks[0]["pc"], 16) == clock + 0x23 and
                    0 <= ms(zones[2], acks[0]) < 2 and ms(acks[0], virqs[0]) > 0,
                    "unmatched border acknowledgement")
            if players:
                require(ms(virqs[0], players[0]) > 0, "player before VIRQ")

    # Isolate the three dispatches leading into the display write. The
    # earlier AltIRQ can span two nested IRQs, so D.Tick alone is misleading.
    window = trace[tops[0]:tops[-1]]
    service = [r for r in rows(run / "service.csv")
               if window[0]["time"] <= r["time"] < trace[tops[-1]]["time"]]
    players = events(window, "player")
    require(len(service) == len(players) and all(
        abs(ms(p, s)) < .0001 and p["value"] == s["count"] for p, s in zip(players, service)),
        "service.csv mismatch")
    acks = [r for r in events(window, "ack") if int(r["value"]) & 8]
    before = [r for r in acks if r["time"] < switch["time"]]
    require(len(before) >= 3 and len(before) < len(acks), "missing surrounding IRQs")
    last = before[-1]
    print(f"{len(frames)} frames, {missed} missing border, {len(acks)} Clock IRQs, "
          f"{len(players)} callbacks, ACK interval {ms(last, acks[len(before)]):.3f} ms")
    lead = window[window.index(before[-3]):window.index(switch)]
    alts = events(lead, "alt")
    dispatch = events(lead, "virq")
    require(len(dispatch) == len(alts) == 3 and all(
        v["value"] == a["value"] and ms(v, a) > 0 for v, a in zip(dispatch, alts)),
        "unmatched AltIRQ calls")
    print("VIRQ to AltIRQ (ms)", *(f"{ms(v, a):.3f}" for v, a in zip(dispatch, alts)))
    if quiet:
        # A poll can return after the next frame starts. Count each whole
        # dispatch by VIRQ entry, including any second call across the edge.
        polls = sum(int(countdown[v["time"]]["polls"]) for v in events(window, "virq"))
        print(f"{len(acks)-len(players)} quiet clocks, {polls} poll calls")
    if idle or quiet:
        return
    start = one([r for r in players if last["time"] < r["time"] < switch["time"]], "player")
    i = players.index(start)
    require(int(service[i + 1]["tick"]) == (int(service[i]["tick"]) + 1) % 65536,
            "unexpected player tick step")
    polls = events(lead, "poll")
    returns = events(lead, "polled")
    exits = events(lead, "exit")
    require(len(polls) == len(returns) == 6 and len(exits) == 3 and
            polls[-2]["time"] < start["time"] < exits[-1]["time"] < returns[-2]["time"]
            < polls[-1]["time"] < returns[-1]["time"] < alts[-1]["time"],
            "unexpected poll sequence")
    print(f"Callback interval {ms(start, players[i+1]):.4f} ms, queued {start['value']}, "
          f"last handler {ms(start, exits[-1]):.3f} ms, second poll "
          f"{ms(polls[-1], returns[-1]):.3f} ms, preceding writes",
          *(r["value"] for r in exits))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--idle", action="store_true", help="expect no OPL service")
    parser.add_argument("runs", nargs="+", type=Path)
    args = parser.parse_args()
    for run in args.runs:
        analyze(run, args.idle)

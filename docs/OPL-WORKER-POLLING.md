# User-process polling on stock EOU

## Experiment design

Keep the [quiet VIRQ countdown](OPL-QUIET-POLLING.md) as the control.
In two plays of each dense song the producer requested 26,395 sleeps
after a full queue and 2,676 during the final drain. All used
`F$Sleep(2)`, normally one EOU tick. A long-rest fixture still made
64,479 drain sleep calls although the player IRQ ran only 19 times.

Test a bounded wait using the remaining VIRQ count in the existing
masked status snapshot. Preserve X (state) and Y (queued records).
Return the count in D to a matched private worker. Only the committed
head can be next. A one-tick reload covers a pending burst or assist.
Leave a margin before the sampled deadline and cap the wait because
preemption can make the snapshot stale. Check the
abort flag again before sleeping. Interrupts remain enabled in user
state. Keep the parser yield, registration, deadline conversion,
burst cap, memory allocation and stock boot unchanged.

Compare actual OS calls and ordered writes on the same disposable
widget and fresh-launch workloads. Check service time, late writes,
endpoint drift, rollover, stop, termination, maps and table cleanup.
Reject a default change if timing or cancellation suffers. A lower
request count alone does not demonstrate a reduction in total CPU time.

## Results

**PASS for fewer requests, ordered writes and restart in MAME.** Keep
this opt-in. The first song's p95 rose slightly and the service has
only three bytes free. Tested December 14, 2026 with patched Mega Mini
MAME 0.289, HD6309 NTSC, 2 MB, EmuDsk and stock EOU 1.0.1.

The five control runs reproduced the earlier modules, chip bus, service,
Clock and CLEAR traces byte for byte. Each of the first three rows
includes a fresh launch after teardown with Calculator and Calendar
still open. The long rest is one play.

| Control → worker wait | Retry sleeps | Drain sleeps | Targeted OS calls | Elapsed polling seconds |
| --- | ---: | ---: | ---: | ---: |
| 11_I_Saw | 11,466 → 11,055 | 1,264 → 1,162 | 26,728 → 24,436 | 6.893 → 6.401 |
| 21_Inter | 14,929 → 12,928 | 1,412 → 1,224 | 34,098 → 28,306 | 8.853 → 7.357 |
| Generated dense | 5,122 → 3,735 | 1,054 → 738 | 13,410 → 8,948 | 3.718 → 2.553 |
| Long rest | 0 → 0 | 64,479 → 16,272 | 193,439 → 32,545 | 64.700 → 9.251 |

Across the two songs, sleeps fell **9.3%** (29,071 → 26,369).
Counting status, explicit drain assist and sleep requests together
gives **13.3% fewer calls** (60,826 → 52,742). The long rest saved
83.2% of those calls with the same 19 IRQ callbacks in 65,538 ticks.

The [observer](../mame/owner-worker.lua) times each visit from the
user instruction at `PSG_QUEUE_STATUS` or `PSG_QUEUE_DRAIN` to the
corresponding sleep instruction. This includes OS service, IRQs and
preemption. It excludes failed appends, sleep execution, wakeup, parser
yields and final status reads that return without sleeping. These
intervals fell **12.6%** (15.747 → 13.758 s) across the four song
plays. Total CPU use is unknown. Median retry cost **rose** from
450.90 to 476.60 µs. On 11_I_Saw, retry time alone rose 5.414 → 5.545 s.
Median drain time fell from 963.25 to 522.41 µs on both songs.

## What changed

1. [Status](../tools/psgstream.asm) copies the driver's remaining
   count into the saved D register under the existing CC save and
   restore. X still reports state and Y reports queue depth. A full
   append can race the consumer, so a later status can show room.
2. [OPL_WorkerWait](../tools/psg-irq-scheduler.inc) uses one tick
   through count five. Counts six and seven request two and three
   ticks. Eight or more requests four ticks at most (about 67 ms).
   For example, at count seven, X=4 requests three ticks, leaving
   four ticks before the next write if the process runs promptly.
   The worker checks cancellation before sleep and on retry. It
   never sets the timer or masks interrupts.
3. Once EOF is queued, [OPL_Status](../tools/opl-paged.inc) calls
   [OPL_AssistDue](../tools/opl-block-ring.inc) before the snapshot.
   This saves the separate $8C service call at every drain check.
   The same helper can send up to 16 due writes, restoring CC between
   records. IRQ still handles EOF. On the four dense plays the worker
   saw completion 1.495 ms after the terminal IRQ observation, down
   from 1.951 ms. This does not measure full process teardown.

**Rejected trials.** A one-tick margin allowed two snapshots to age
61.96 and 61.35 ms. At the sleep instruction only one tick remained.
The ring held, but the requested sleep extended beyond the next wake.
A separate trial extending waits only at count eight or higher raised
the first 11_I_Saw peak to 63.29 ms. With the selected margin, 87
counts changed between snapshot and sleep on the two songs. None of
the 1,599 longer requests overshot the live count at that instruction.
Preemption afterward can still delay refill. The margin is empirical.

## Regression checks

| Song and launch | Peak after key-on (ms) | p95 after key-on (ms) | Peak including setup (ms) |
| --- | ---: | ---: | ---: |
| 11_I_Saw, first | 57.56 → 57.56 | 30.27 → 30.48 | 159.84 → 155.68 |
| 11_I_Saw, fresh | 31.94 → 31.65 | 16.40 → 16.41 | 129.11 → 125.90 |
| 21_Inter, first | 46.03 → 46.03 | 28.87 → 28.87 | 138.47 → 135.87 |
| 21_Inter, fresh | 29.34 → 29.34 | 14.46 → 14.39 | 121.72 → 119.97 |

- **PASS for dense playback.** All 232,670 source writes matched in
  order with zero underruns, exact startup and mute, unchanged endpoint
  drift and MPI restoration. IRQ peaks stayed at 2.599 ms running and
  3.063 ms terminal, with a 26-write cap. Deferrals rose 3,316 → 3,319.
  The helper peaked at 294.45 µs. No mapping errors in 261,760 copies.
  See the [dense measurement method](OPL-DENSE-TIMING.md).
- **PASS for layout.** Two 1,600-record banks and eight cached records.
  Resident code grew 2,144 → 2,159 bytes plus 398 bytes of state.
  Ten pages still fit at $3600 then $2B00. ToolShed verified OPLPages
  (2,589 bytes, CRC 3E6C1F) and cctopl (6,703 bytes, CRC 65790E).
  Launcher and descriptor matched. Boot disk and startup matched.
  The standard player and three IRQ packages rebuilt byte-identically.
- **PASS for coexistence.** Both widgets survived restart and both
  directory listings were visible. A separate counter advanced from
  0004 to 0018 during playback. Generated dense and steady six-write
  loads also passed fresh launch at 512 KB. Delayed CLEAR, both
  16-bit rollover fixtures and two CCT cases (7,267 and 13 writes)
  retained ordered output and terminal mute.
- **PASS for stop and recovery.** Interrupt and forced worker death
  muted during a long rest with 3,803 ticks left. The signal woke the
  worker about 18 ms into a four-tick sleep. On the generated melody
  the forced stop matched 99 writes, then a fresh play matched all 251.
  WAV output on the last two channels was active at 57 and 78 seconds
  and silent at 59, 65 and 93 seconds (one-second windows). Two plays
  through the same installation also matched. Injected VIRQ failure
  returned 237 with no callbacks. Service, IRQ, DAT and allocation
  snapshots returned to baseline on these isolated cleanup tests.
- **Still open.** The [display switch](OPL-CALLBACK-GAP.md) still
  lost a border during silence (34.003 ms between acknowledgements
  with zero player callbacks or polls in that second). **NOT RUN**
  on physical hardware. Repeat with both widgets, disk and mouse use,
  dense music, cancellation during a sustained note, restart and
  listening checks. Verify MPI spacing and cleanup on the real board.

## Reproduce and roll back

Use the [disposable media prerequisites](PLAYBACK-OWNER-PROBE.md#reproduce-on-disposable-media).
Choose unused output directories. Always rebuild worker and service
together. The status contract is private to this matched pair.

```sh
python3 scripts/make-owner-fixtures.py build/worker-fixtures
(
  export OWNER_LAYOUT=paged OWNER_LOW=1 OWNER_TIMING=dense OWNER_BUDGET=26
  export OWNER_QUIET=1 OWNER_WORKER_TRACE=1 OWNER_GAP=1
  export OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_REPLAY_MODE=d
  for park in 0 1; do
    export OWNER_PARK=$park
    track=build/worker-fixtures/dense.vgm
    run=build/worker-dense-$park
    OWNER_REPLAY_AT=159 OWNER_SECONDS=285 bash scripts/run-owner-probe.sh "$run" d o "$track"
    python3 scripts/check-stock-opl.py --fresh --timing "$track" "$run"
    python3 scripts/check-opl-worker.py "$run"
    track=build/worker-fixtures/wrap.vgm
    run=build/worker-wrap-$park
    OWNER_SECONDS=1165 bash scripts/run-owner-probe.sh "$run" d o "$track"
    python3 scripts/check-stock-opl.py --timing "$track" "$run"
    python3 scripts/check-opl-worker.py "$run"
    python3 scripts/analyze-owner-gap.py "$run"
  done
  unset OWNER_GAP OWNER_AFTER_WRITE
  for mode in s k; do
    run=build/worker-stop-$mode
    OWNER_ACTION='' OWNER_SECONDS=84 bash scripts/run-owner-probe.sh "$run" "$mode" o "$track"
    python3 scripts/check-opl-worker.py --stopped "$run"
    python3 scripts/check-opl-polling.py --stopped "$run"
    for ext in dat map svc irq; do cmp "$run/before.$ext" "$run/final.$ext"; done
  done
)
```

Use `cross.vgm` for a countdown across zero, `OWNER_SWITCH_DELAY=3`
for delayed CLEAR or `OWNER_RAM=512K` for reduced memory. For local
songs use the [dense replay times](OPL-DENSE-TIMING.md#reproduce-and-roll-back).
The [worker checker](../scripts/check-opl-worker.py) pairs entries,
driver snapshots and sleep instructions by PID in `worker.csv`.
Compare `service.csv`, `poll.csv`, `bus.csv`, `gap.csv`, `run.log`,
`ident.txt` and the widget and directory screenshots separately.
Omit `OWNER_PARK` and `OWNER_WORKER_TRACE` to return to quiet playback.
No boot change is needed.

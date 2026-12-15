# Quiet OPL playback on stock EOU

## Experiment design

The [window-switch trace](OPL-CALLBACK-GAP.md#controls-and-cost) measured
569 µs from Clock's VIRQ entry to the keyboard and display call even
when no write was due. The player itself took 85 µs. The second poll
used 360 µs. Leave OS-9's polling rules and the stock boot intact.

Test only the [dense, low-placement build](OPL-DENSE-TIMING.md). When
the first committed record is in the future, set the driver's own
remaining VIRQ count to that distance. EOU Clock (517 bytes, CRC
`972B38`) loads the count at `$004A`, decrements it at `$004C`, marks an expired
packet and stores its reload at `$0061` before calling the poller.
Keep the reload at one for due bursts. A count above one lets Clock
continue without requesting a poll on our behalf. Other devices can
still request polls. Never change a vector, the table or another packet.

Check every countdown and wake against observed Clock service. Compare
quiet, burst, rollover, stop, restart and failure cases. Reject any
lost write, stale timer after restart, extra page, missed deadline in
serviced ticks, or breach of the dense IRQ limits (2.73 ms running,
3.85 ms terminal). Compare individual write delays separately. Measure
the display switch separately. A countdown has no independent source
of elapsed time if the GIME skips a border.

## Results

**PASS for reducing IRQ polling. The 34 ms interval remains.** December
14, 2026, patched Mega Mini MAME 0.289, NTSC HD6309, 2 MB, stock
EOU 1.0.1 and EmuDsk. **NOT RUN** on a physical CoCo.

The two dense songs used **64.7% fewer calls through D.Poll** over
four plays. Time from Clock's VIRQ entry to its call through D.AltIRQ
fell **36.9%**, from 38.020 to 23.997 emulated seconds. That interval
includes OPL work, polling and Clock bookkeeping. It excludes the
keyboard/display call, user process, other kernel work and IRQ return.
It measures only this part of the CPU cost.

| Track | Serviced ticks | Player callbacks with countdown | Poll calls, control → countdown | Dispatch seconds, control → countdown |
| --- | ---: | ---: | ---: | ---: |
| 11_I_Saw | 18,550 | 7,206 | 37,100 → 14,412 | 16.483 → 10.755 |
| 21_Inter | 24,298 | 7,917 | 48,596 → 15,834 | 21.537 → 13.242 |
| Generated dense | 10,790 | 1,396 | 21,580 → 2,792 | 9.233 → 4.417 |
| Generated long rests | 65,538 | 19 | 131,076 → 38 | 37.318 → 3.676 |

The first three rows include a fresh detached launch after teardown
with Calculator and Calendar still open. The last row is a single play.
The control called the player once per serviced tick. Every dispatched
player IRQ cleared carry, so Clock polled a second time. During countdown
ticks there were zero polls in these captures. A quiet tick averaged
55.873 µs versus 569.346 µs for a control tick with no writes near CLEAR.

### How the next wake works

1. [Start](../tools/psgstream.asm) arms one tick and seeds the private
   tick word with `$FFFF`. Clock's first dispatch advances it to zero.
2. The [IRQ](../tools/opl-dense.inc) consumes up to 26 due records.
   When it reaches a future one, `OPL_ArmQuiet` sets the time until
   that deadline. At tick 10 with the next record due at 14 it writes
   four to the count and 13 to the tick word. Clock visits 4, 3, 2, 1.
   On expiry the player increments 13 to 14. The intervening three
   ticks cost no player calls. This private word cannot report elapsed
   time during a rest, so the deadline diagnostic is excluded.
3. If a burst exhausts the budget, the one-tick reload stays in effect.
   The [process helper](../tools/opl-block-ring.inc) can also arm the
   next wake after catching up. It does so under the same saved CC as
   its existing queue check and clears Deferred before resuming.
   No producer can insert an earlier record ahead of that committed head.
   Stop and close remain independent of the next wake.

An IRQ-only trial used 16,514 callbacks on the two songs and raised
the first 11_I_Saw peak to 58.21 ms. Sharing the routine with the
helper used 15,123 and restored the first-launch peak. No changes to
EOU, the timer hardware, the launcher, the worker or the descriptor.

### Timing and preservation

| Track, launch | Peak after key-on (ms) | p95 after key-on (ms) | Peak including setup (ms) |
| --- | ---: | ---: | ---: |
| 11_I_Saw, first | 57.56 → 57.56 | 30.24 → 30.27 | 156.31 → 159.84 |
| 11_I_Saw, fresh | 31.65 → 31.94 | 16.41 → 16.40 | 128.97 → 129.11 |
| 21_Inter, first | 46.03 → 46.03 | 28.81 → 28.87 | 135.88 → 138.47 |
| 21_Inter, fresh | 29.34 → 29.34 | 14.38 → 14.46 | 121.50 → 121.72 |

- **PASS for ordering and cleanup.** All 232,670 writes matched, zero
  underruns, exact startup and mute, unchanged endpoint drift. Running
  and terminal IRQ peaks stayed at 2.599 and 3.063 ms. The helper
  peaked at 294.45 µs. No mapping errors in 261,760 copies. The two
  1,600-record banks, eight-record cache, MPI restores and port delays
  stayed in place. Directory reads and fresh launches passed with both
  widgets open. The generated dense case also passed at 512 KB.
- **PASS for space.** The private paged service exposes only the
  state/count GetStat operation. Omitting unreachable SCF diagnostic
  dispatch in this build leaves 2,144 code bytes plus 398 state bytes,
  18 free bytes in ten pages at `$3600` then `$2B00`. ToolShed identified
  OPLPages at 2,574 bytes, CRC `D362A4`. Boot disk and startup matched.
  The standard player and three IRQ packages rebuilt byte-identically.
- **PASS for wake timing.** The [observer](../mame/owner-poll.lua)
  samples the registered packet immediately before Clock stores its
  new count. The [checker](../scripts/check-opl-polling.py) reconstructs
  the expected wake from each queued deadline and checks every pending
  flag, callback tick and dispatch interval. Callback intervals now
  include planned rests up to 4,096 ticks. Both rollover fixtures
  delivered seven writes, including a ten-tick jump from `$FFFF` to
  `$0009`. The terminal IRQ with four writes and mute reached 3.338 ms.
- **PASS for cancellation.** Interrupt and forced death each muted and
  restored maps, service and IRQ tables with 3,803 ticks left in a rest.
  Both stopped the generated parity tune after 99 writes. A fresh launch
  after forced death played all 251. The last two WAV channels had signal
  at 57 s, silence at 59 and 65 s, signal at 78 s and silence at 93 s
  in one-second windows. Injected VIRQ failure returned 237 before music
  and restored tables. Human listening is still open.
- **Other coverage.** A repeat played both 251-write passes. OPL2 CCT
  and COMITEK.CCT matched 13 and 7,267 writes. A separate visible counter
  advanced from 0004 to 0018 over 14 seconds. Strict one-second response
  under all loads remains unverified.

### Why the window switch still matters

During the long rest the one-second CLEAR trace had 59 complete
frames, 58 Clock dispatches, **zero player calls and zero poll calls**.
GrfDrv changed resolution at line 18 instead of 43. The new body began
at 19, so 225 lines would end at 244. Retrace still won at 243.
[The idle control](OPL-CALLBACK-GAP.md#controls-and-cost) began at 17.
Moving CLEAR three seconds later on the generated dense song also
left one missing border. On each private song the write moved to line
28. Neither enlarging the burst cap nor shaving time off a callback
that never ran can restore this interrupt.

Keep this experiment opt-in. The reduced polling cost comes with
small timing changes in the table above. The [worker experiment](OPL-WORKER-POLLING.md#results) measures
refill and completion checks separately and retests cancellation. On hardware, repeat the
[display comparison](OPL-CALLBACK-GAP.md#decision-and-physical-checks),
test concurrent devices and stop during a sustained note. The live
packet behavior has only been verified with this Clock and kernel.

## Reproduce and roll back

Use [fresh disposable media](PLAYBACK-OWNER-PROBE.md#reproduce-on-disposable-media).
The first loop compares the same generated song with and without the
countdown. Use new output directories each time.

```sh
python3 scripts/make-owner-fixtures.py build/poll-fixtures
(
  export OWNER_LAYOUT=paged OWNER_LOW=1 OWNER_TIMING=dense OWNER_BUDGET=26
  export OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_POLL=1 OWNER_GAP=1
  track=build/poll-fixtures/dense.vgm
  for quiet in 0 1; do
    export OWNER_QUIET=$quiet
    run=build/poll-dense-$quiet
    OWNER_REPLAY_AT=159 OWNER_REPLAY_MODE=d OWNER_SECONDS=285 \
      bash scripts/run-owner-probe.sh "$run" d o "$track"
    python3 scripts/check-stock-opl.py --fresh --timing "$track" "$run"
    python3 scripts/check-opl-polling.py "$run"
    python3 scripts/analyze-owner-gap.py "$run"
    run=build/poll-wrap-$quiet
    OWNER_SECONDS=1165 bash scripts/run-owner-probe.sh "$run" d o build/poll-fixtures/wrap.vgm
    python3 scripts/check-stock-opl.py --timing build/poll-fixtures/wrap.vgm "$run"
    python3 scripts/check-opl-polling.py "$run"
    python3 scripts/analyze-owner-gap.py "$run"
  done
  for mode in s k; do
    run=build/poll-stop-$mode
    OWNER_QUIET=1 OWNER_ACTION='' OWNER_SECONDS=84 \
      bash scripts/run-owner-probe.sh "$run" "$mode" o build/poll-fixtures/wrap.vgm
    python3 scripts/check-opl-polling.py --stopped "$run"
    for ext in dat map svc irq; do cmp "$run/before.$ext" "$run/final.$ext"; done
  done
)
```

Substitute `cross.vgm` for the second rollover case. Use
`OWNER_SWITCH_DELAY=3` or `OWNER_RAM=512K` for the other generated dense
runs. For local songs use the [dense replay times](OPL-DENSE-TIMING.md#reproduce-and-roll-back).
Compare `poll.csv`, `gap.csv`, `service.csv`, `bus.csv`, `run.log` and the
widget and directory screenshots. The [bus checker](../scripts/analyze-opl-bus-prefix.py)
with `--single-track --stock-mpi` reports a one-write prefix and exact
mute on the stopped long rest. Its exit status is 1 for a partial song.
Omit `OWNER_QUIET`, `OWNER_POLL` and `OWNER_GAP` for the original dense
control without extra tracing.

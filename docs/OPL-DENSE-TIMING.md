# Dense OPL timing on stock EOU

## Design and controls

Keep the [low placement](OPL-STOCK-BOOT.md#fresh-launch-after-eof),
two 1,600-record banks, eight-record cache, 736-sample deadline conversion
and OS-9 registration lifetime fixed. The existing 16-write assisted build
is the control. During the first 11_I_Saw run the largest delay from the
first key-on was 103.85 ms at 62.629 s. The write landed six callbacks
after its deadline. The six preceding callback intervals were each about
16.69 ms and the over-budget counter advanced every time. The later
34 ms callback gap at 111.625 s is a separate limit.

Test a bounded IRQ loop that walks committed cache entries directly and
returns the cursor to the ordinary consumer before leaving the handler.
Retain one saved and restored MPI selection per register pair, all bank
and deadline checks, normal queue accounting and foreground assistance.
Measure the same cap first, then spend the saved time on a larger cap only
if callback duration permits. Compare both launches separately. Reject a
timing win that loses writes, stretches the running IRQ, leaves callbacks
or maps behind, grows past ten pages or breaks the widget workload.

## Results

**PASS for improved burst delivery in patched Mega Mini MAME 0.289.**
HD6309 native, NTSC, 2 MB, stock EOU 1.0.1, EmuDsk, December 14, 2026.
**NOT RUN** on physical hardware. All values below are emulated milliseconds.
Each cell compares the assisted 16-write control with the dense 26-write
candidate. The first launch includes opening GShell, Calculator and
Calendar. The second is a fresh detached command after teardown with the
same widgets still running. Both include a visible `dir /h1` during music.

| Track and launch | Source writes | p95 after first key | Peak after first key | Peak including setup |
| --- | ---: | ---: | ---: | ---: |
| 11_I_Saw, first | 49,252 | 35.38 → 30.24 | 103.85 → 57.56 | 199.05 → 156.31 |
| 11_I_Saw, fresh | 49,252 | 19.22 → 16.41 | 43.76 → 31.65 | 136.79 → 128.97 |
| 21_Inter, first | 67,083 | 32.80 → 28.81 | 67.68 → 46.03 | 156.21 → 135.88 |
| 21_Inter, fresh | 67,083 | 17.46 → 14.38 | 45.58 → 29.34 | 135.23 → 121.50 |

The [analyzer](../scripts/analyze-opl-bus-prefix.py) compares every
ordered address/data pair against the decoded source. For the key-relative
columns it subtracts the observed delay of the first melodic key-on from
all subsequent write delays. It includes every later write, including
non-note registers. No setup cost is removed from the final column.

- All 232,670 source writes across the four candidate plays matched, with
  zero underruns and exact startup and terminal mute sequences. First-run
  callbacks with deferred work fell from 969 to 721 and 1,356 to 961.
- At the original cap of 16 the new loop peaked at 1.707 ms, but peak
  lateness remained 103.65 / 67.24 ms. Raising the cap to 26 brought the
  larger timing improvement. An earlier 28-write trial reached 2.737 ms,
  above the 2.73 ms running target, and was discarded.
- At 26, peak running callback time fell from 2.728 to 2.599 ms. Terminal
  callbacks fell from 3.745 to 3.063 ms on both dense songs. Total time
  inside the measured handler over both launches fell from 9.19 to 7.50 s
  and 11.68 to 9.77 s. The [observer](../mame/owner-probe.lua) measures
  entry through `OK`. Dispatcher cost, other interrupt masking and user
  process CPU time are outside these measurements.
- Both masks were set on entry for all 42,848 candidate callbacks.
  Each selected pair used MPI `$34` and restored `$33`. Minimum observed
  address-to-data spacing was 11.17 µs and data-to-restore was 7.82 µs
  (previously 10.61 µs each). Peak mapped interval was 74.87 µs.
  No restoration errors in 261,760 ring copies. The process assist body
  reached 294.45 µs. Verify physical port spacing and NMI safety.
- The [restart checks](OPL-STOCK-BOOT.md#fresh-launch-after-eof) passed
  for both songs. The service still occupied ten pages at `$3600` and
  `$2B00` on the two launches. Code grew by 68 bytes to 2,148 bytes.
  State stayed at 398 bytes, leaving 14 bytes free. ToolShed verified
  OPLPages at 2,578 bytes, CRC `9E4E32`. Launcher, descriptor and worker
  were byte-identical to the low control. The original player and three
  standard IRQ packages rebuilt unchanged. All four package tests passed.

## Following the change in assembly

1. [IRQ](../tools/psgstream.asm) advances the same clock and grants a
   finite budget. [OPL_IRQNext](../tools/opl-dense.inc) keeps the record
   pointer in X and the number of committed records in W. The producer
   cannot run inside this handler. Save the count before refilling and
   publish both values before returning to the process. Stop at the first
   future deadline. A gap marker consumes one budget unit.
2. [RingPeek](../tools/opl-block-ring.inc) copies at most eight records,
   limited by the committed count and bank boundary. A partial tail now
   uses one mapping. `OPL_Pair` reads register/value at offset 2 in the
   cache or offset 1 above saved CC in `OPL_WritePort`. The same macro
   selects the chip, sends one pair with both delays and restores MPI.
3. At EOF, `OPL_IRQEnd` leaves the marker queued if more than four
   records have already been consumed. The following callback mutes.
   The [generated stress case](../scripts/make-owner-fixtures.py) ended
   with 25 writes at the EOF timestamp. Combining these with all 55 mute
   writes took 5.29 ms. With the guard it took 3.063 ms at the terminal
   callback, with 14.62 ms between last data and first mute versus
   11.17 ms on the original control. Explicit stop bypasses this guard.

## Other checks and limitations

- **PASS** for 32,965 generated burst writes per launch and two fresh
  32,400-write runs at 512 KB. OPL2 CCT and COMITEK.CCT matched 13 and
  7,267 writes. Interrupt and forced worker death each preserved the
  first 3,581 writes and muted. Relaunch after forced death delivered
  all 49,252 writes. The last two 48 kHz WAV channels were active at
  67 s, silent at 69 and 72 s, active at 90 s and silent at 241 s in
  one-second windows. Injected VIRQ failure returned 237 before playback.
  The stop, failure and CCT tests restored maps and tables.
- **PASS for ordering across rollover.** A generated 65,538-callback
  run exercised long gap markers and deadlines `$FFFF`, `$0000`, `$0001`.
  All seven writes matched. Four writes sharing the EOF callback with
  mute took 3.338 ms. The final write was 70.16 ms early over 1,093.77 s
  from the first write. The 736-sample conversion remains an approximation.
- **Still open.** Both first launches contained a [34 ms callback gap](OPL-CALLBACK-GAP.md)
  when MAME skipped a bottom border during the GShell-to-text switch.
  Endpoint drift from key-on was +15.07 / +13.86 ms
  on the first launches and −1.62 / −2.83 ms on the second. Faster delivery
  cannot supply a missed tick. A separate visible counter moved from
  0004 to 0017 over 14 seconds. Strict one-second responsiveness, physical
  audio, full interrupt latency and PAL/6809 remain unverified. A concurrent
  second player can still encounter [237](OPL-STOCK-BOOT.md#evidence-from-separate-launches).

## Reproduce and roll back

Use [the existing disposable-media setup](PLAYBACK-OWNER-PROBE.md#reproduce-on-disposable-media)
and new output directories. The generated fixtures require no private songs.

```sh
python3 scripts/make-owner-fixtures.py build/dense-fixtures
track=build/dense-fixtures/dense.vgm
for timing in assist dense; do
  run=build/dense-$timing
  budget=16
  if [ "$timing" = dense ]; then budget=26; fi
  OWNER_LAYOUT=paged OWNER_LOW=1 OWNER_TIMING=$timing OWNER_BUDGET=$budget \
    OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_REPLAY_MODE=d \
    OWNER_REPLAY_AT=159 OWNER_SECONDS=285 \
    bash scripts/run-owner-probe.sh "$run" d o "$track"
  python3 scripts/check-stock-opl.py --fresh --timing "$track" "$run"
done
OWNER_LAYOUT=paged OWNER_LOW=1 OWNER_TIMING=dense OWNER_SECONDS=1165 OWNER_ACTION='' \
  bash scripts/run-owner-probe.sh build/dense-wrap w o build/dense-fixtures/wrap.vgm
python3 scripts/analyze-opl-bus-prefix.py --single-track --stock-mpi \
  build/dense-fixtures/wrap.vgm build/dense-wrap/bus.csv
```

For local raw VGMs substitute 11_I_Saw with replay/total 231/427 seconds
and 21_Inter with 291/555. The [checker](../scripts/check-stock-opl.py)
uses the observed control ceilings rounded up to 2.73 ms running and
3.85 ms terminal including the stress fixture. These are regression limits
for this experiment. Inspect `calendar.png`, `directory.png` and
`replay-directory.png` with `service.csv`, `run.log` and `bus.csv`.
Use `OWNER_TIMING=assist OWNER_BUDGET=16` to restore the low-placement
control. Keep `OPL_DENSE` on the research branch.

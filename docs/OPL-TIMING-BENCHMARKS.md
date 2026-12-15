# OPL timing benchmarks and regression status

## What is measured

All current captures are MAME emulated time, not host wall-clock time or
physical CoCo measurements. `scripts/analyze-opl-bus-prefix.py TRACK CAPTURE`
decodes the local source and compares bank/register/value pairs. It reports
matching prefix and relative lateness from the first source/output pair,
including median, p95, p99 and number more than one 60 Hz tick late. A complete
prefix does not by itself prove a valid end marker, no later replay, successful
cleanup, pitch accuracy or zero observer drops. Zero-time initialization
bursts especially require both source-timeline and first-audible-note timing.

`python3 scripts/analyze-opl-workload.py /private/path/*.vgm` describes actual
source timestamps; it neither executes playback nor certifies physical
feasibility. A 12-write/tick, 60 Hz budget can output at most 720 pairs per
second on average and at most 12 per serviced tick. For N simultaneous writes,
at least ceil(N/12) service opportunities are required; source writes are not
simultaneous at the chip. This lower bound excludes IRQ dispatch, other
processes, OS services, and real-chip access gaps. No final acceptable
musical-lateness thresholds have been agreed or validated by listening.

## Reference observations

| Workload / build | Status | Evidence and precision |
| --- | --- | --- |
| DOOM `11_I_Saw.vgm` / 12-write idle Shell | PASS for order, timing limited | Earlier isolated run matched 49,252/49,252; max relative lateness 729 ms, median 145 ms. Host trace and recorded WAV under ignored `build/opl-doom11-evidence/`. |
| Same track / 12-write + GShell launch | FAIL | Reproduced error 246 and underrun. New isolated baseline from 2026-11-11 starts at 65.516 emulated s; GShell command at 70.523; state=3, underrun=1 at 72.208. Captures under ignored `build/audio-diagnostics/` when retained. |
| Same track / 512 records + GShell | FAIL | 512-record candidate entered underrun at 74.294 emulated s after GShell command at 71.090. Matched first 2,471/49,252 writes. Added RAM and extra startup fill did not prevent this failure. |
| Same track / 768 records | FAIL to establish playback | On this isolated boot no driver-start event was observed; screenshot captured at timeout. Cause needs instrumentation before attributing it to RAM. |
| Same track / 1,024 records | FAIL to start | EOU displayed `Error: Not enough free RAM for that file`; no driver-start event. Cause/allocator stage not yet isolated. |
| Full DOOM corpus static demand | PASS for decode only | All 23 files decoded (796,382 writes); every file has at least one 60 Hz bin above 12 writes; largest same-tick demand 491. This is not playback validation. |
| 6309 idle/counter and generated CCT/VGM regressions | Historical PASS with timing limitations | Four DOOM files and generated tests described in [OPL3-IRQ-INTEGRATION.md](OPL3-IRQ-INTEGRATION.md). Four of 23 is not the full corpus. |
| 6809/512 KiB, real Mega Mini | NOT TESTED | Current driver and user binary are HD6309-oriented. |

The full 23-track idle corpus execution is retained under
`build/audio-diagnostics/doom-idle-corpus/`, with exact write and mute-group
comparison. The worst relative event lateness was 813.60 ms; the worst
per-track median was 227.88 ms. Host observer versions changed during that
run, so repeat frozen instrumentation before comparing sub-millisecond costs.
The directory and all music remain ignored.

## Required workload matrix

| Scenario | Current status for new candidate |
| --- | --- |
| Idle Shell, every DOOM track | PASS for ordered writes and observed mute, timing limited; 23/23, 796,382/796,382 writes, zero sampled underruns. Lifecycle/resource proof remains NOT TESTED. |
| Directory scans and sustained floppy/VHD I/O | NOT TESTED |
| Editor and repeated window switching | NOT TESTED for new candidate; user reported success on a prior track |
| GShell cold / warm start, navigate, exit | FAIL for cold launch in tested candidate; warm/navigation/exit NOT TESTED |
| Multiple simultaneous application loads | NOT TESTED |
| CPU-intensive foreground and independent counter | NOT TESTED for new candidate; earlier compatibility build passed a counter case |
| OS-9 process memory pressure | NOT TESTED |
| Repeated start/stop, rapid track change, stop in burst | NOT TESTED |
| Normal EOF cleanup / invalid, truncated, unsupported input | NOT TESTED for new candidate |
| Repeated playback without reboot / after failure | NOT TESTED |
| Complete IRQ/VIRQ, block, path and device-ownership audit | NOT TESTED |
| Physical audio comparison and calibrated latency | NOT TESTED |

Before claiming success, specify numerical tolerance per class of workload,
measure actual pitch and audio timeline, verify non-dropped trace and independent
process health, compare observer-on/off outcomes, and include exact binaries,
media identities and OS/kernel/MAME configuration. Longest IRQ-off windows,
producer scheduling gaps versus deliberate waiting, disk blocking time and
resource snapshots remain unmeasured by the simple CSV observer.

A 512-record/eight-write experimental configuration also **FAILed** the
GShell case, reaching 2,589 matching writes before underrun with 1,176 ms
maximum relative lateness in that prefix. The GShell process was observed at
priority 139 versus the producer's 128. This is not an endorsed scheduling
change or proof of physical behavior; raising producer priority and claiming
success without measuring other processes would be unsafe.

## Phase 2: deadline and starvation measurements

Measured in the private 6309/2 MiB MAME configuration described in
`OPL-SCHEDULER-DIAGNOSTICS.md`. Relative lateness uses the first matching source
and output writes as zero, not an absolute audio clock. Percentiles are over
writes, not songs or independent executions. IRQ cost is emulated elapsed
entry-to-exit time; it includes any emulated interruption and is not a
measurement of real hardware. The maximum producer runnable-but-not-current
span below is a **lower bound derived from 60 Hz snapshots**, not the maximum
actual scheduling gap. The observer did not measure system/user/interrupt CPU
shares or every interrupt-off interval.

| Case, all with 12-write IRQ budget | Result and measured timing | Other progress / limits |
| --- | --- | --- |
| Predecoded six-second prefix, idle, priority 128, yield 128, full retry 2 ticks | 1,933/1,933 in order, sampled completion, no sampled underrun; p95 652 ms, max 719 ms | No GShell; diagnostic process data 11,011 bytes |
| Same predecoded prefix with GShell +2 s | 1,364/1,933, underrun at +3.404 s; p95 669 ms, max 719 ms; runnable gap >=534 ms | GShell launched; no interactive functionality claim |
| Predecoded, GShell, priorities 139, 145, 160 separately | Each 1,364/1,933 and underrun; runnable gap >=517 ms; max 719 ms | No demonstrated benefit from priority alone |
| Predecoded, GShell, priority 128, yield 255 and retry 1 | 1,395/1,933 and underrun; max 719 ms | Yield change alone insufficient |
| Predecoded, GShell, priority 160, yield 255 and retry 1 | 1,933/1,933, no sampled underrun; p95 652 ms, max 719 ms; runnable gap >=534 ms | Prefix only; independent workload and GShell interaction not established |
| Streamed diagnostic with same combined policy, GShell | 2,744/49,252, underrun at +8.928 s; max 729 ms; runnable gap >=1.001 s | Full-track candidate FAIL; this alone rejects it |
| Same streamed diagnostic plus screen-writing counter, three deterministic runs | 49,252/49,252 in each, no sampled underrun; p95 250 ms, max 728 ms; IRQ p95 1.927 ms, max 3.878 ms | Counter advanced, but overwrote the GShell screen; interactive GShell NOT TESTED. Identical emulated timing is not three independent load/jitter trials. |

For the full matched counter run, the first-to-last source write span was
154.601088 s and output span was 154.815514 s, yielding **214.426 ms endpoint
drift** relative to the first write. This is separate from maximum individual
lateness. The source's total duration, 154.772494 s, includes time after the
last register write and is not the correct denominator for that endpoint
comparison. Both quantities are relative; they do not measure startup latency
or audible physical output.

The source starts with 481 writes at the same timestamp. At 12 per 60 Hz
interrupt, these require at least 41 service opportunities (about 0.67 s):
this bounded consumer cannot meet all those simultaneous source deadlines.
A measured emulator address-to-data minimum of 10 microseconds and
subsequent-data-to-next-address minimum of 54 microseconds imply that the
emulated software/bus path itself cannot emit simultaneous writes either;
the tick budget, scheduling, and actual device timing must not be conflated.
The synthetic 64-microsecond sum is a lower-bound observation of this MAME
path, not a specification or proof of real-hardware timing. First-write
alignment also hides startup latency. IRQ duration reached 5.044 ms in a
failed full-stream run; increasing work per interrupt without fairness and
interrupt-latency measurements is not justified.

The predecoded control removes source reads and VGM parsing during playback,
not GShell I/O, driver system calls, or producer scheduling. The failing
stream and predecoded cases both lost occupancy during the same launch window;
the snapshots cannot prove which process or kernel path consumed every missing
cycle. Priority/yield-only changes are quarantined diagnostics, not a fix.
The next architecture to evaluate is a bounded, measured driver-consumer
redesign that can service dense bursts with a strict interrupt-time budget,
paired with batched process-to-driver transfer, while preserving EOU process
fairness. Validate that option against actual OPL3 bus timing, complete
resource cleanup, GShell input and independent windowed work before promotion.
No kernel patch or privileged user-process calls are justified by these tests.

## Phase 3 isolated pair experiment

The A/B/C/D six-second GShell matrix and exact controls are in
[diagnostics](OPL-SCHEDULER-DIAGNOSTICS.md#phase-3-paired-transfer-experiment-2026-11-11).
All four underrun: scalar/12 produced 1,364 matching pairs, pair/12 1,420,
scalar/16 1,364 and pair/16 1,364, of 1,933. Pair/12 delayed the observed
failure from 3.404 to 3.688 seconds, but did not fix it. At 16 writes, peak
relative prefix lateness fell from ~719 to ~536 ms, while ordinary IRQ p95
elapsed time rose from 1.927 to 2.539 ms. Maximum handler elapsed, including
failure mute, was approximately 4.27–5.04 ms. No independent input or GShell
interaction test establishes that either handler limit is safe. Actual CPU
cycle budgets, per-bank cost and total system-state entry cost remain NOT
MEASURED; do not convert MAME emulated elapsed time to an exact cycle count.

First-to-last drift for the four incomplete matching prefixes was 5.4, 21.7,
5.4 and 5.4 ms; because the failed prefixes end at different source deadlines,
these are diagnostic observations, not successful track timing or comparable
whole-song drift. The full stream and corpus were not rerun for these
experimental variants. All release and hardware acceptance gates remain open.

## Phase 4: measured counter cycles and feasibility

The Phase 4 counter is MAME HD6309 `total_cycles()`, directly exposed by a
read-only host patch. It is not a physical CoCo measurement. Exact controls,
module verification, capture limitations and the failure timeline are in
[diagnostics](OPL-SCHEDULER-DIAGNOSTICS.md#phase-4-cpu-counter-and-producer-wakeup-2026-11-11).
Cycle intervals below include any intervening interrupt, wait or dispatch;
medians are observed distributions, not proofs that every call is atomic.

| Measured span | Typical counter cycles | Evidence and limits |
| --- | ---: | --- |
| One successful scalar I$SetStt, user instruction to return | 1,826 median, 1,809 minimum | 1,348 matched successful calls; p95 5,159 with possible preemption |
| Two accepted same-deadline writes via pair I$SetStt | 2,174 median and minimum | 653 observed full pairs, p95 2,181; pair-only probe, not integrated into cctopl |
| Pair with one accepted / first rejected | 2,008 / 1,736 median | 38 partial / 161 rejected calls; not complete two-event transfers |
| User call to driver SetStat entry | 1,018 median | Both successful scalar and full-pair distributions; includes OS-9/file-manager dispatch |
| Driver entry to first append critical-section entry | 103 scalar / 127 pair median | Includes driver dispatch and validation, not solely kernel mode transition |
| One accepted append entry to unlock | 206 median | Per record for both; tap-to-tap includes instructions just outside the mask, not exact mask duration |
| Last append unlock to user return | 499 scalar / 547 pair median | Includes remaining driver, SCF/IOMan and return path |
| Scalar probe next-record setup to call | 49 median | Probe only, not VGM parsing or actual streamed-player decode cost |
| Pair probe next-record setup to call | 102 median | Same restriction; additional user-side pair checks |
| Audio handler entry to exit | p95 3,448; max 9,026 | Baseline, includes the expensive terminal failure/mute path; not all system IRQ work |

For these successful calls, 2 × 1,826 versus 2,174 is **1,478 fewer
counter cycles per two writes**, about 40.5% of the two scalar syscall spans.
This excludes probe setup, retries and preemption differences. The mixed
GShell pair run saw 653 full pairs, 38 partials and 161 rejected first writes
in the captured portion; it still underruns. No defensible complete streamed
VGM decoding cost, total producer CPU share, system-call-only entry/exit cost,
or saving under a full real playback workload was measured.

On the streamed baseline the first two seconds after start accepted 1,049
records (about 525/s, subject to queue backpressure) and consumed 1,049. During
+2.0 to +2.8 s it published 75 (94/s) and consumed 75; from +2.8 to +3.4 s
it published **zero** and the consumer removed 240. These are measured
workload rates, not independent maximum sustainable CPU capacities. The track
requests 820, 230, 159 and 272 source writes in its first four one-second
windows. The first 481 are simultaneous, while the existing cap permits at
most 12 × 60 = 720 writes/s across interrupt opportunities and needs at least
41 opportunities for that initial group. Even a continuously available
producer cannot make all those original timestamps on this consumer.

The measured post-race queue had 228 records at +2.857601 s and was empty at
+3.404394 s: roughly **0.547 s** of observed runway for this particular
record sequence. A record count is not a fixed amount of time; simultaneous
and sparse event distributions differ. The actual producer sleep call took
1,864,985 cycles (~1.042 s) to return, longer than that runway. The recorded
full-song idle run in Phase 2 had 214.426 ms first-to-last endpoint drift;
the failing baseline prefix here has 10.503 ms endpoint drift but individual
relative lateness reaches 728.535 ms. The prefix endpoint is not a whole-song
comparison. Both consumer service granularity and producer unavailability must
be addressed; more records or a higher write cap are not validated solutions.

## Phase 5: measured wake and backpressure

The verified clock-to-active-queue tap places the original OPL producer's
eligibility at cycle 116,725,713; it did not resume in KrnP2's sleep routine
until 118,560,939, **1,835,226 cycles (~1.0254 s)** later. It had entered
`F$Sleep(2)` with 228 records after status had reported 12 free slots. The
queue had 216 records at clock activation and emptied before resumption.
Deadline-policy C with a silent independent workload woke at 182,284,973 and
resumed at 184,158,735, **1,873,762 cycles (~1.0469 s)** later. At sleep it
had 240 queued, tick 170, last deadline 203; its <32-tick threshold correctly
chose X=2 for that 33-tick snapshot. That snapshot was not a dispatch bound.
See [scheduler diagnostics](OPL-SCHEDULER-DIAGNOSTICS.md#phase-5-wakeup-dispatch-and-deadline-aware-experiment-2026-11-11)
for verified module identities and complete timelines.

With GShell posted +2 s and the same earlier-started, screen-independent
process, two deterministic trials each produced:

| Policy | Ordered prefix of 49,252 | Underrun | Worst / p95 relative prefix lateness | Direct p95 IRQ duration |
| --- | ---: | ---: | ---: | ---: |
| A Original | 1,366 | 3.404394 s | 728.562 / 677.694 ms | 3,448 cycles |
| B Recheck | 1,365 | 3.404400 s | 728.524 / 677.709 ms | 3,448 cycles |
| C Deadline-aware | 1,364 | 3.404287 s | 728.420 / 677.606 ms | 3,448 cycles |

The source track remained incomplete in every run. In A and B, an accepted
`I$SetStt` call spanned approximately 1.04 s after the IRQ-safe publication
had already completed. The ordinary successful call median remained 1,826
cycles; p95 reflects preemption. C's extra horizon queries and X=1 yields can
consume additional system-call CPU and were not proved harmless to interactive
work. Silent progress timestamps demonstrate that one process advanced, not
that GShell navigation or all OS services remained usable.

On a separate six-second, memory-resident prefix without the silent process,
C scalar delivered 1,395/1,933 before underrun and D paired 1,364/1,933. The
D capture observed 628 full pairs (median 2,174 cycles), 38 partial pairs
(median 2,008), and 194 first-event rejections (median 1,736), plus 46 scalar
successes and eight scalar errors after instrumentation attached. Summed
call-to-return intervals were 1,965,931 counter cycles for those observed D
calls; the C capture summed 4,087,541 cycles across 1,382 successful and 101
failed scalar calls, including one >1-million-cycle interruption. These are
**elapsed counter spans**, include retries and other processes, cover different
prefixes, and are not pure producer CPU costs or a valid standalone throughput
comparison. Full-stream D is NOT TESTED.

The separate dense PSG regression delivered all 3,603 ordered source writes
in 30 seconds, recorded completion, and sampled no underrun with GShell launch
and silent progress. It nevertheless showed three full-retry `F$Sleep(5)`
entries with two queue slots free. Maximum relative PSG event lateness was
38.117 ms and end-to-end write drift 38.039 ms for this generated track; UI
interaction, physical sound, stop/restart and cleanup remain NOT TESTED.

## Phase 6: event density, blocks and 64-byte transport

The 23 locally supplied DOOM VGMs were decoded without committing their
music; all 796,382 source writes round-tripped through the host-only exact
sample-timestamp block codec. Windows below are half-open and show the
maximum **event-count** window for each duration. The grouped byte count is
for that particular window; it is not proven to be the maximum byte count
across every window of the same duration. Source events at the same timestamp
cannot all be output simultaneously on a physical serial register bus.

| Window / source | Events | Existing 5-byte records | Grouped 240-byte max blocks | Grouped 64-byte max blocks |
| --- | ---: | ---: | ---: | ---: |
| 1.05 s, corpus peak, `21_Inter` | 1,081 | 5,405 B | 3,672 B / 16 blocks | 5,001 B / 80 blocks |
| 1.50 s, corpus peak, `21_Inter` | 1,308 | 6,540 B | 4,461 B / 19 blocks | 6,081 B / 97 blocks |
| 2.00 s, corpus peak, `21_Inter` | 1,520 | 7,600 B | 5,190 B / 22 blocks | 7,080 B / 113 blocks |
| 1.50 s, `11_I_SAW` peak | 945 | 4,725 B | 3,261 B / 14 blocks | 4,443 B / 71 blocks |

If a design reserves fixed 240-byte slots, the corpus 1.5 s example requires
19 × 240 = 4,560 bytes, not 4,461; fixed 64-byte slots require 97 × 64 =
6,208 bytes. The largest one-millisecond window was 491 events at a track
start; ignoring the first two seconds, the largest was 139. The densest
post-start 1.5 s window contained 1,043 events (`21_Inter`, near 100.227 s).
The measured producer active-to-resume gap was 1.025–1.047 s in two runs.
A 1.5-second design target is an illustrative ~0.45-second margin over the
longer observation, not a guarantee against longer scheduler, disk or user
loads. Record count is not a stable time horizon, and producing/queuing those
records before playback is an additional scheduling problem.

The non-audio guest transport probe transferred an opaque 64-byte buffer from
one user process to private system scratch with `F$Move`, then verified all
64 bytes by diagnostic readback. Zero length, 65 bytes and a wrapping logical
pointer were rejected. On each of a 2 MiB and a 512 KiB MAME boot, 100
observed calls reached the success marker. The matched results on each were:

| Host-tapped interval | Samples | Median | p95 | Scope |
| --- | ---: | ---: | ---: | --- |
| User I$SetStt call to return | 100 | 3,403 cycles | 4,153 cycles | Length/DAT validation, F$Move, checksum and OS dispatch |
| Driver F$Move call to return | 100 | 802 cycles | 802 cycles | One validated 64-byte copy; preemption can affect maxima |
| Kernel mask-entry to mask-exit taps | 100 | 211 cycles | 211 cycles | Around kernel's mapping/TFM, a proxy rather than exact full mask duration |

At the nominal 1,789,772 Hz counter rate these medians are about 1.90 ms,
0.45 ms and 0.118 ms respectively. The experiment accepts only one copy per
call, has no actual event-block queue or consumer and includes no source
packing, block parsing, event publication or audio output. Therefore comparison
with the previous 1,826-cycle scalar **event publication** is not an
end-to-end saving measurement. It does establish that a bounded OS-9 system
copy is executable on both tested memory sizes. Full-block transfer, partial
acceptance under real queue pressure, cancellation, signal safety and saved
hardware state remain NOT TESTED.

The existing OPL service remains capped at 12 writes per 60 Hz callback. The
491-write burst requires at least 41 service opportunities, so greater
preloading can protect availability but cannot make every simultaneous source
deadline. Phase 4 measured 3,448 cycles p95 and 9,026 cycles maximum for
audio IRQ entry/exit, the latter including the failure/mute path. That does
not establish a safe larger interrupt budget. The [YMF262 data sheet](https://www.bitsavers.org/components/yamaha/YMF262_199411.pdf)
requires at least 32 master clocks between address and data and before the
next address/data write; physical board oscillator, bus delays, IRQ jitter
and audible output remain unmeasured. No MAME-only write acceleration was
introduced.

For the 1.5-second `21_Inter` source window above, assuming service starts at
the source epoch with no earlier writes, the existing 12-write consumer can
service at most 91 callbacks × 12 = 1,092 writes even allowing
both endpoint opportunities. At least 216 of 1,308 source writes therefore
cannot be serviced by their source-window deadlines by that model, irrespective
of buffer capacity. This is a service-cap bound, not a physical-chip speed
measurement. A separate faster or differently scheduled consumer would need
an independently justified interrupt budget and hardware-pacing validation.

The Phase 6 1,024-record scalar comparison was selected because the worst
1.5-second `11_I_SAW` window has 945 events. It did not start: the 5,451-byte
driver static request returned `E$MemFul` on both 512 KiB and 2 MiB EOU boots.
Verified kernel branch taps identified the selected DAT block's marker `$03`
(`RAMinUse|ModBlock`) where the allocator required exactly `$01`. This is an
observed system-map allocation constraint for that placement, not a universal
maximum safe buffer size. The block format is not yet connected to playback.

The independent generated 30-second dense YM2149 fixture was rerun on both
RAM configurations with GShell launch and a silent process. Each matched
3,603/3,603 ordered source writes, observed completion state 2, and sampled no
underrun; max relative lateness was 38.117 ms. These are tests of the existing
PSG driver, not of Phase 6 blocks. GShell navigation, sound quality,
stop/restart, allocation cleanup, and real hardware remain NOT TESTED.

## Phase 7: fixed-slot queue measurements and consumer gate

These direct host cycle traces are for the synthetic, non-audio queue at the
configured approximately 1.79 MHz CPU. Six deterministic runs, three on each
memory configuration, yielded the same values (13 copies and 10 publications
per run):

| Operation | Observed cycles | Scope |
| --- | ---: | --- |
| 64-byte F$Move call to return | 802 | Includes its internal mask, excludes slot validation and call setup |
| F$Move kernel interrupt-masked interval | 211 | About 118 µs, with the actual matched KrnP1 |
| Publication entry to saved-CC restore | 33 | About 18 µs; this span ends before the restoring instruction |
| Publication after ORCC to after CC restore | 31 | About 17 µs; observed in the last two runs, excludes execution of ORCC itself |
| Synthetic consuming IRQ entry to exit | 114 | No OPL writes; empty IRQ observed at 16 cycles |
| I$SetStt with three accepted two-event slots | 5,559 | Six synthetic events; about 1,932 events/s for this one batch |
| I$SetStt with one accepted two-event slot | 3,091 | About 1,158 events/s for this fixture; no disk, decoding or GShell |

These elapsed-call rates are not sustainable playback rates and cannot be
extrapolated to 17-event slots, since validation cost changes. Open, close, cancellation and status critical-section durations were not measured. Full-queue
retries, real event packing, scheduling, timestamp dispatch and audio output
add costs. These measurements do not demonstrate a CPU saving against a
scalar **audio** implementation. F$Move and publication intervals are
separate; no observed copy contained an IRQ. See the raw `events.csv` files.

The current measured 12-write audio handler has ordinary 12-write durations
up to 3,455 cycles in the Phase 5 trace; terminal failure/mute reached 9,026
cycles. A previous 16-write experiment measured up to about 2.543 ms (about
4,551 cycles at 1.789772 MHz, derived from time rather than a direct cycle
counter). These are different runs, not a controlled safe-budget benchmark.
At a hypothetical 3,500-cycle allowance, the observed 12-write maximum nearly
uses the allowance while the observed 16-write interval exceeds it. This is
only a comparison, not a validated cycle-budgeted implementation or safe OS
latency threshold. A real bounded implementation must account for exception,
dispatch, terminal mute, competing IRQs, hardware bus delays and actual CPU
speed, and demonstrate responsiveness. No such consumer was implemented or
passed in Phase 7.

The Phase 6 491-write simultaneous burst takes at least 41 opportunities at
12 writes/tick or 31 at 16, before accounting for tick alignment and earlier
work: roughly 667 ms or 500 ms *between first and last* opportunities at
60 Hz. A different count cap changes the bound but cannot satisfy all those
simultaneous source deadlines; actual hardware cannot emit 491 writes at the
same instant either. A timestamp-aware strategy needs an explicit lateness and
CPU-budget policy, not only more queue slots. Physical YMF262 and Mega Mini
bus timing have not been measured, and MAME completion is not parity evidence.
Because the audio consumer gate has not passed, no end-to-end queue player,
GShell playback stress, timing drift comparison or 512 KiB/2 MiB promotion was
run in this phase.

## Phase 8: independent synthetic OPL service

The `OPLBench` driver is an isolated 12-write-per-tick experiment, not a
queue consumer. Each callback writes register `$20`, alternating banks and
value zero, preserving the MPI select and prior CC around each pair and using
the existing two-LBRN delays after address and data. No VGM timestamps,
source decoding, notes, disk access or queue are involved. On 2 MiB the
short guest test yielded 120 captured service callbacks; on 512 KiB, 119 were
captured because observation began after startup. Each captured callback
contained exactly 12 ordered pairs and completed. The longer GShell-startup
run captured 599 complete callbacks / 7,188 ordered synthetic pairs on each
configuration; screenshots show the GShell desktop. Interactive GShell,
independent-process progress and disk activity were **not tested**.
The first 2 MiB load attempt typed an incomplete shell command and is retained
as `build/phase8/load-2m`; the successful retry is `load2-2m`.

| Directly observed span | Cycles, min / median / p95 / max | Interpretation |
| --- | --- | --- |
| Service handler entry to its final instruction, all captured services | 1,414 / 1,414 / 1,414 / 1,414 | About 0.790 ms at 1.789772 MHz; excludes IRQ wrapper/dispatch and final instruction execution |
| Bank 0 routine entry to caller's next instruction | 85 / 85 / 85 / 85 | Includes select, both gaps and restore; excludes call instruction |
| Bank 1 routine entry to caller's next instruction | 85 / 85 / 85 / 85 | Same scope |
| Register-address bus write to data bus write | 19 / 19 / 19 / 19 | Approximately 10.6 µs in this MAME model |
| Routine entry to register-address write | 34 / 34 / 34 / 34 | Includes MPI selection and instruction overhead, not a separately isolated MPI cost |
| Synthetic loop selection to bank routine entry | 19 / 19 / 19 / 19 | Not a real timestamp/block decode measurement |

At 60 Hz, 12 writes per callback have a nominal ceiling of 720 writes/s. The
handler body alone accounts for roughly 4.74% of CPU cycles at the nominal
clock; total IRQ utilization and fairness were not measured. The minimum
observed data-to-next-address interval was 96 CPU cycles (between callbacks
it is longer). The original burst and 1.5-second demand still exceed the
720-write ceiling. Therefore this test does not demonstrate source deadline
correctness or improvement over the existing consumer, despite the shorter
synthetic handler. A timestamp-aware parser, event lateness, accumulated drift,
actual OPL sound, register collision/ownership, full OS IRQ entry/exit,
independent progress and disk/interactive load need their own tests.

The 60 Hz virtual interrupt is OS-9-supported and bounded but too coarse for
simultaneous dense writes. Smaller bursts at a higher rate trade per-event
latency against greater dispatch overhead; no higher-frequency implementation
has been tested. A board-timer IRQ and hybrid grouping are architectural
possibilities only: the Mega Mini timer and IRQ routing are not implemented by
the current emulator or shown safe for EOU ownership. No global vector,
clock, or board timer was taken over. A defensible service budget cannot be
established from these isolated captures.

## Phase 9: real-source replay and IRQ cost

These are **predecoded, preloaded** isolated MAME drivers with no producer or
file parsing during service. The source sample-zero epoch is aligned with the
first service handler entry, which is favorable; real startup latency and
IRQ-recognition/stacking costs are excluded. The timestamped window rounds
source due times upward to a 60 Hz tick. Lateness is data-port write time
minus original source time, and drift below is last lateness minus first.
The same ordered-byte and timing results were observed on both 512 KiB and
2 MiB; this is not independent multitasking or physical-device verification.

| Local source / service | Matched writes | p95 / max lateness | First-to-last drift | Busy handler max | Vector fetch through resume max |
| --- | ---: | ---: | ---: | ---: | ---: |
| `07_On_th`, 491 simultaneous opening writes, cap 12 | 491/491 | 635.013 / 668.390 ms | 668.314 ms | 1,773 cycles | 4,237 cycles |
| Same burst, cap 24 | 491/491 | 317.939 / 334.627 ms | 334.551 ms | 3,465 cycles | 5,911 cycles |
| `21_Inter`, dense 1.5-s window, cap 12 | 1,308/1,308 | 678.262 / 737.029 ms | 310.541 ms | 1,980 cycles | 4,444 cycles |
| Same window, cap 24 | 1,308/1,308 | 319.100 / 360.168 ms | 9.716 ms | 3,876 cycles | 6,322 cycles |

Vector-to-resume values include CPU return from RTI and OS service after the
kernel vector, but not CPU interrupt arrival/stacking before that vector. The
24-write window's worst observed vector-to-resume span alone is about 3.53 ms
at 1.789772 MHz; it is not a demonstrated acceptable IRQ budget. The p99
window lateness was 720.429 ms at cap 12 and 353.290 ms at cap 24. The latter
numbers are not a judgment of audible quality or a physically safe cadence.
The window's final lateness was 310.624 and 9.800 ms respectively; low final
drift can coexist with severe intermediate deadline misses. Every actual
register bank, address, and value was checked against the source bytes.

The IRQ handler for the window has timestamp gate, queue-index and bounds
work. Its 1,980-cycle maximum for 12 writes exceeds the prior synthetic
1,414-cycle body; the difference is not a separately instrumented pure decode
cost. At the nominal clock, the 12-write and 24-write handler-body maxima are
about 1.11 ms and 2.17 ms. OS dispatch, other IRQs, acknowledgement and initial
CPU stacking add cost. No complete arrival-to-return, mask-duration distribution,
interrupt-delay, CPU-utilization, interactive GShell or disk-progress result
was obtained for these candidates. A limited silent-process progress test is
reported below.

The offline `analyze-phase9-deadlines.py` compares due-only 12-write service,
a hypothetical 24-write service and an idealized chip-only serialization
bound. Its inputs are source bytes but its results are a simulation, **not**
the MAME results above. For the `21_Inter` window its 32-master-clock model
at an assumed 14.31818 MHz gives about 2.15 ms maximum serialization delay;
this is only an optimistic floor under that assumed chip timing, excludes CPU,
MPI and bus constraints, and is not physically measured. MAME shows much
larger additional 60-Hz/software backlog. The script's due-only 12 policy is
not a distinct optimized consumer from the 12-cap due-gated MAME variant.
Higher-frequency and hybrid mechanisms are NOT RUN: an EOU-safe timer and
ownership have not been proven. A fixed 24-cap counterfactual improves the
measurements but is **not accepted** without a demonstrated IRQ budget and
responsiveness. Deadline accuracy and fairness remain open.

### Limited background-work check

Additional private 512 KiB and 2 MiB runs started `silentprog`, launched
GShell, and then replayed the 1.5-second window from memory with each cap.
Every run again matched 1,308/1,308 writes and the lateness figures above.
The independent process's validated opcode tap recorded one increment during
each measured register-write interval: 1.803 s at cap 12 and 1.502 s at cap
24. Adjacent progress observations occurred near -0.065, +0.936/+0.937 and
+1.938 seconds relative to the first audio write. A screenshot in
`build/phase9/work24c-2m/during.png` shows the GShell desktop half a second
into the cap-24 replay; other runs captured the desktop after the replay.
This demonstrates some independent process progress under this short workload,
not an uninterrupted one-second bound or general fairness. GShell was launched
before the replay; directory navigation, mouse/keyboard input, window
switching, launching applications and disk work were NOT TESTED. The failed
initial `work12-2m` setup omitted the silent process due to mistyped injected
input; `work12b-2m` is the corrected test. No candidate passes the GShell
acceptance gate on this evidence.

## Phase 10: accounting-budget comparison

All rows use the same preloaded 1.5-second `21_Inter` trace on the same 60 Hz
EOU service, with GShell opened before replay and one validated silent-process
tick during the register-write interval. Both 512 KiB and 2 MiB runs matched
1,308/1,308 ordered register triples. Source zero is aligned to first service,
and source deadlines are rounded up to service ticks. No file producer or
queue is involved. The 12/24 rows are Phase 9's workload runs; the accounting
row was repeated twice on each RAM configuration with identical results.

| Policy | p95 / maximum lateness | Last-event lateness / drift | Max handler body | Busy vector-to-resume max | Captured callback spans / write interval |
| --- | ---: | ---: | ---: | ---: | ---: |
| Due-gated fixed cap 12 | 678.262 / 737.029 ms | 310.624 / 310.541 ms | 1,980 cycles | 4,492 cycles | 12.79% |
| Due-gated 3,000-cycle **model** allowance, max 14 | 570.324 / 620.977 ms | 59.805 / 59.718 ms | 2,429 cycles | 5,013 cycles | 14.26% |
| Due-gated fixed cap 24 | 319.100 / 360.168 ms | 9.800 / 9.716 ms | 3,876 cycles | 6,335 cycles | 14.07% |

The fixed allowance accounts 500 cycles plus 175 per event; actual handler
cycles are not measured by the guest, so this is not a hard deadline
mechanism or a proven upper bound. Percentages sum the observed
vector-to-resume spans intersecting each observed write interval; they include
clock and other work within those callbacks, omit pre-vector interrupt
stacking and unrelated IRQs, and omit all producer and foreground CPU. They
are **not** total CPU use. The larger cap finishes the source interval sooner,
so the percentages are not a direct total-work comparison. Median/max busy
vector-to-resume for the adaptive candidate were 3,986/5,013 cycles; a
separate joystick-input attempt reached 5,901. Full IRQ arrival-to-return,
keyboard response and disk latency are NOT MEASURED. One nonintrusive progress
tick during a 1.55 s trace and a visible desktop do not satisfy interactive
GShell acceptance.

For 491 simultaneous writes, at the assumed 14.31818 MHz chip clock the
Yamaha 32-clock address/data and 32-clock data/next-address minima imply an
optimistic first-address-to-last-data floor of `(32 + 490*64)/14.31818 MHz`
= **2.192 ms**, before CPU and board overhead. At the assumed 1.789772 MHz
CPU, each 32-chip-clock gap corresponds to about 4 CPU cycles; these are
separate clock domains. MAME's tested primitive measured 19 CPU cycles from
address to data, and at least 96 cycles from one data write to the next
address in the synthetic stream. Physical signal widths, bus timing,
oscillator frequency and chip wait states were not measured. No claim follows
that the 2.192 ms floor is physically achievable on a CoCo 3.

Independently of chip pacing, 491 writes at 12 per 60 Hz opportunity require
41 opportunities, at least 666.7 ms between first and last service starts;
the actual Phase 9 last write was 668.390 ms after its assumed source epoch.
At 24 they require 21 opportunities, at least 333.3 ms between starts; the
actual was 334.627 ms. These are service-opportunity bounds, not a precise
additive breakdown of all delays. For illustration only, 14 writes at 60 Hz
need 36 opportunities (583.3 ms between starts), seven at 120 Hz need 71
(also 583.3 ms), and 14 at 120 Hz need 36 (291.7 ms). **No 120 Hz source was
implemented or tested**; extra interrupt overhead, ownership and fairness
could invalidate those hypothetical choices. The queue-depletion contribution
is zero by construction in these preloaded tests and remains unknown under
streamed GShell load. Source burst serialization, periodic service backlog,
software cost and producer starvation are distinct but cannot be subtracted
into an exact causal budget from these measurements alone.

## Phase 11: passive ownership result and offline frequency model

The Phase 11 ownership gate prevented an active GIME timer experiment. The
REL initializer and MAME's active timer/blink state are described in
[GIME-TIMER-OWNERSHIP.md](GIME-TIMER-OWNERSHIP.md); 512 KiB and 2 MiB passive
runs do not measure timer callback latency, jitter, full interrupt cost,
restoration, queue safety, or audio scheduling improvement. The applicable
measured Phase 10 figures remain the 1,308-write replay values in the table
above. In particular, 5,013 cycles for the 14-write busy vector-fetch to
resume span excludes recognition/initial stacking; no full IRQ cost was
obtained in Phase 11.

The following are **offline simulations**, not MAME results. They use the same
local `21_Inter` 1.5-second, 1,308-write source window preloaded in memory,
exact source sample timestamps, nominal 1.789772 MHz CPU, assumed 150 cycles
to the first data write, 170 per later event, and a hypothetical 1,500-cycle
vector-to-resume base per periodic callback. They do not model a real GIME
timer, chip bus signals, IRQ stacking, producer scheduling, GShell or other
CPU demands. Estimated IRQ share is model cycles divided by modeled elapsed
cycles; it is not measured utilization or a demonstrated safe budget.

| Hypothetical service | Model p95 / max lateness | Assumed IRQ share | Why it is not a candidate result |
| --- | ---: | ---: | --- |
| 60 Hz, 14 writes | 569 / 620 ms | 13.0% | Model sanity comparison; Phase 10 provides the real 60 Hz experiment. |
| 120 Hz, 7 writes | 570 / 628 ms | 18.0% | Similar nominal writes/s, more assumed callback overhead; 120 Hz source unvalidated. |
| 120 Hz, 14 writes | 277 / 304 ms | 18.3% | Assumes double service throughput and a timer/IRQ ownership contract not established. |
| 240 Hz, 7 writes | 281 / 307 ms | 28.4% | Assumes still more callbacks and ignores real system interference. |

The event spacing assumptions exceed the earlier measured synthetic MAME
register-write interval, but the model does not synthesize or verify physical
address/data pulses. The hardware-serialization floor and MAME write pacing
are distinct from scheduling precision. The model is reproducible with
`python3 scripts/model-phase11-periodic.py <private-21_Inter.vgm>`; do not
commit source music or generated traces.

## Phase 13: no measured board-timer rate

The physical fresh-boot `FF7F=03 FF40=00 FF42=00` observation and the
separate MAME `$FF40` storage scaffold do not measure the Mega Mini timer,
CART/FIRQ dispatch or audio timing. No new timer or IRQ delivery rate, jitter,
full interrupt cost, bounded audio service or physical pacing result is
available. The Phase 9/10 measured 60 Hz replay results and the clearly
labeled Phase 11 hypothetical frequency models remain the relevant limits;
none is evidence that the board timer supports those rates. See
[MEGAMINI-TIMER-INTERRUPT-ARCHITECTURE.md](MEGAMINI-TIMER-INTERRUPT-ARCHITECTURE.md).

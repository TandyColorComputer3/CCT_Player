# OPL scheduling diagnostics and experimental plan

## Physical error 207 lifecycle follow-up

The physical 2 MiB CoCo report now isolates the sequence to foreground
completion followed by background playback and GShell, without clockpack.
The clean EmuDsk MAME boot still does not reproduce error 207. A follow-up
of seven foreground completions followed by background playback and GShell
compared the full system-page map, physical-block map and system DAT at
each idle point; all seven matched the pre-playback snapshot exactly.
The eighth song delivered all 251 ordered writes, GShell reached its desktop,
and no verified F$SRqMem return hook reported failure. This does not cover
interactive GShell or every possible resource/allocator path. See
[the parity investigation](OPL-PARITY-SONG.md#extended-lifecycle-follow-up)
for source-review limitations and preserved `build/parity-gshell-lifecycle8/`
evidence. Physical before/after reports are needed to identify what differs
in the CoCoSDC boot before claiming either a leak or a fix.

## Baseline and evidence

Source checkout `2522d5a57bbf2a37503503da50719ede792893f4` plus pre-existing
working-tree changes; the changes are not represented by that commit alone.
LWASM 4.22; MAME 0.289 upstream commit
`f34f02505e32c1993c6a782b6814232cbfc74e36`, project Mega Mini patch SHA-256
`2eff2d8ff963c8524ccecd22d6d8747d7d23c6cd2fc934863b089c9637ce8bff`.
Baseline 12-write standalone SHA-256
`d040b615beeb4173f6f36c4eb2301f0620214f76552d4a01a712d50d9573089a`.
Original builds and disks were copied to ignored `build/audio-baseline-20261111/`
with `SHA256SUMS` before any new build. Existing evidence is preserved.
Use 6309 EOU, 2 MB, private copies of the boot, EOU and test media, and the
separately patched Mega Mini MAME. Actual physical hardware is NOT TESTED.

The historical reproducible failure is `11_I_SAW.vgm` during GShell launch;
the saved host-side event trace is `build/opl-gshell-evidence/direct/bus.csv`.
`python3 scripts/analyze-opl-queue-trace.py FILE --start 110.7 --end 111.5`
reports 42 running IRQ samples, occupancy 240 down to 1, one observed
underrun, and 0.665502 emulated seconds from the last observed append attempt
to the final running IRQ sample. The final gap is right-censored: it does not
establish that the producer was runnable or which OS service held it. The
observer's append entry is an attempt, not necessarily a successful append;
these figures do not distinguish a disk block, scheduling delay or CPU cost.
Emulated time is distinct from host wall time. Zero missed events and complete
lifecycle cleanup cannot be established from this failing trace.

The 11 track contains 49,252 OPL writes, including 481 at timestamp zero;
its source lasts 154.7725 s. Previous 12-write MAME runs completed without
GShell, preserving source order but reaching 729 ms maximum relative lateness.
The IRQ consumes at most 12 records per serviced nominal 60-Hz tick (720
records/s in the best steady state), not 720 arbitrary timestamped writes/s
with deadline accuracy. The 481-write zero-time burst alone requires at least
41 service opportunities at that budget: about 0.67 s before the last burst
write, even assuming an uninterrupted, prefilled queue and ignoring CPU and
chip timing. This is an intrinsic current-design deadline miss; increasing
queue size can absorb scheduling gaps but cannot remove burst lateness.
The real YMF262's documented write setup/data spacing and IRQ wall-time must
be measured alongside any higher service-rate experiment.

## Candidate comparison before modification

| Candidate | Potential benefit | Costs and unknowns | Decision |
| --- | --- | --- | --- |
| Existing 240-entry queue, 12 writes/tick | Small six-page driver; ordered bounded writes | Reproduced starvation; 729 ms relative lateness | Preserve as baseline |
| Larger static queue, same 12-write IRQ | Absorbs more producer descheduling; no new IRQ calls | More system RAM; longer initial filling; 16-bit indexing and 8 KB package limit; cannot fix simultaneous-write deadlines | Separate 512-entry experiment only, compare measurements |
| Batched producer-to-driver transfer | Fewer system calls per event | Requires documented process-to-system copy/ownership, bounded locking and signal cleanup; exact transfer costs unknown | Design and measure separately |
| Larger IRQ burst | Faster backlog drain | Increases worst-case interrupt latency and may violate audio bus timing or OS responsiveness | Reject until measured physical and EOU bounds justify it |
| Higher-resolution independent timing | Lower tick quantization | IRQ/FIRQ, coexistence, clock ownership and physical timing not yet established | Research only; no kernel changes |

A 512-entry queue uses 2,560 bytes for records plus bank tags versus 1,200
bytes now (an extra 1,360 bytes, before word-index and alignment effects).
At 12 due writes/tick, 512 records represent at most 42.7 serviced ticks
(about 0.71 s at 60 Hz); 240 represent 20 ticks (0.33 s). This is an upper
bound on continuous worst-case consumption, not the playback time represented
by a queue: events have varying timestamps and future silence. In particular,
a larger queue must not be advertised as a fixed-duration buffer.

The experiment must preserve values and order, report latency and missed
events, test normal/abort cleanup, demonstrate independent counter and GShell,
and retain baseline behavior on a separate build. It must not rely on a MAME
acceptance result as evidence of physical hardware compatibility. If system
allocation or module placement fails, report it rather than silently lowering
the requested buffer or replacing the baseline.

## First isolated candidate results (2026-11-11)

The preserved baseline and new candidate were run on a newly rebuilt MAME
0.289 and private media. `mame/opl-gshell-capture.lua` records an optional
host-only CSV; it never executes guest-side formatting or I/O in IRQ context.
The baseline reproduced the failure. A 512-entry, 12-write IRQ build had
8,183 module bytes combined, 2,891 bytes driver data, good module CRC
`B0FA94`, and reached a 512-record initial queue. It still reached underrun
after GShell started. It is NOT an accepted replacement. A 1,024-entry build
required 5,451 bytes driver data and reported insufficient RAM before the
trace observed a start. A 768-entry build required 4,171 bytes driver data;
no start was observed in its test and the cause is unresolved. None of these
builds has passed physical allocation, 6809, broad cleanup or timing gates.

The 512-record captured window had periods with no append-attempt records
while the IRQ remained active; attempts are not successful-publication counts
and do not classify the producer state. Instrumented vs uninstrumented
comparisons and the process/OS call trace are still required. The 512, 768 and
1,024 source paths are gated by `OPL_QUEUE_512`, `OPL_QUEUE_768` and
`OPL_QUEUE_1024` and must never be confused with the baseline. Rebuild one
explicitly only for private experiments:

```sh
lwasm --6309 --format=os9 --includedir=. --define=OPL_DRIVER \
  --define=OPL_QUEUE_512 --define=IRQ_BUDGET=12 \
  --symbols --list=build/oplstream-512.lst -o build/oplstream-512 tools/psgstream.asm
cat build/cctopl build/oplstream-512 build/opls > build/cctopl-512-standalone
```

Use `OPL_QUEUE_768` or `OPL_QUEUE_1024` for the other experiments. Verify the
package remains at most 8,192 bytes and inspect `os9 ident`; do not replace a
mounted disk or baseline file. Capture offsets and CRC depend on the listing.
No candidate is suitable for distribution or physical hardware use yet.

## Observer comparison and handler cost

A second isolated baseline run added host taps for IRQ entry/exit and process
ID. It reproduced state 3 / error 246 at 72.208 emulated seconds. Of 513
observed handler entry/exit pairs, the median was 0.049 ms, p95 1.927 ms,
and maximum 4.878 ms, including the failure path and host-observer effects.
This is not a direct measurement of maximum IRQ-disabled time, and pair
matching depends on the shared `OK` return hook. A no-queue/no-bus-hook run
with GShell posted at the same scheduled emulated time also displayed error
246 and then opened GShell. It supports that the failure is not introduced
solely by queue/bus hooks; it is not an instrumentation-overhead measurement
for each individual latency statistic. Screenshots/logs are under ignored
`build/audio-diagnostics/observer-comparison/`.

On the instrumented 512-entry run, GShell was posted at 71.090 s; sampled
occupancy fell from around 510 in second 71 to 4 at 74.277, followed by
underrun at 74.294. Append-attempt observations are not a scheduler state
trace. This run establishes that doubled record capacity alone does not solve
this particular workload. The 23-track source analysis found all 23 have at
least one tick bin above the 12-write budget; the largest is 491 writes.

## Batch-copy caution from local kernel source

The local NitrOS-9 Level II source
`level2/modules/kernel/fmove.asm` documents F$Move task-based source and
destination pointers and implements a system-state-only call. Its 6309 path
masks interrupts while mapping two DAT slots and executing a TFM of up to
256 bytes; the source comments estimate up to 774 cycles for that copy. At a
nominal 1.78 MHz, 774 cycles alone is about 0.435 ms, before other entry/exit
costs. This is source inspection, not a measurement of the running kernel,
and does not establish that a caller in a particular driver can safely pass a
user buffer or that the hardware state is appropriate. A batching design must
bound and measure the copy, validate path ownership and task/DAT lifetime,
restore maps/CC on every exit, and define cancellation/partial-publication
semantics. Calling F$Move directly from user state or the IRQ is not justified.

## Producer scheduling samples and corpus pass

An additional 60-Hz host-side sample used the live OS-9 process queues and
process module names. During seconds 71–72 in the reproduced baseline failure,
the producer (PID 3, `cctopl`) was found on the active queue in 48 sampled
frames; it was not the current process in those samples. The currently running
process was PID 2, whose module was `Shell` (the process launching GShell),
or PID 1. Earlier, while the queue was full, the producer was often on the
sleep queue. These are instantaneous samples and do not prove exact run-queue
wait time, priority policy, or disk-block duration. They do support CPU/OS
scheduling competition as a concrete contributor, not a demonstrated failure
of song-file reads. The observer was changed during a broader corpus run;
that run is suitable for event-order checks but not a controlled comparison of
instrumentation overhead across all tracks.

The fresh 12-write idle-Shell MAME matrix subsequently matched all 23/23
private DOOM tracks: 796,382/796,382 source writes in exact order, each
followed by three observed 55-write mute groups; no sampled IRQ entry reported
an underrun. The capture started at the first running IRQ, so this does not
cover startup preparation writes, prove lack of unobserved post-capture replay,
or audit IRQ/VIRQ tables, resources or guest exit code. Maximum relative write
lateness across those runs was 813.60 ms (`01_Title.vgm`), and the largest
per-track median was 227.88 ms (`13_Theyr.vgm`). This is a conditional event
order pass and a timing-quality failure, not a release pass. The current
capture does not establish physical output or audible quality.

Command used with private copied media (never the mounted originals):

```sh
python3 scripts/run-opl-corpus.py \
  --lab /path/to/audio-eou-lab --mame /path/to/cct-mame-0289/coco \
  --corpus /path/to/audio-eou-lab/corpus \
  --output build/audio-diagnostics/doom-idle-corpus \
  --rompath "/path/to/audio-eou-lab/roms;$HOME/Library/Application Support/Ample/roms"
```

`--lab` holds private `boot.dsk`, `baseline.dsk`, `eou.vhd`, `tracks.vhd` and
ROM lookup tree; prepare and verify those paths and hashes first. MAME exits
before reusing any of these images for the next track. Actual paths and media
are local ignored data. This run changed host observer implementation as it
progressed, and the first track was analyzed before p95/p99 reporting was
added. Recompute those statistics from the saved capture before comparing
percentiles, and use a frozen, hashed observer for any repeatable benchmark.

A subsequent sampled process identity run showed `cctopl` PID 3 and `Shell`
PID 2 both at priority 128. Their process names and priorities were read from
the local system process descriptor; this does not measure dispatch latency
or justify changing priority. During the failure window, some 60 Hz samples
found `cctopl` queued runnable while `Shell` was current. A priority boost
could alter fairness and is not adopted without separate independent-process,
input and GShell responsiveness measurements. Captures are under ignored
`build/audio-diagnostics/observer-comparison/`.

A 512-record candidate with an eight-write IRQ limit also failed during the
same GShell launch. It produced 2,589/49,252 ordered writes before underrun;
maximum relative event lateness for that prefix was 1,176 ms. The host sample
identified the launched `gshell` process (PID 4) at priority 139; `cctopl`
was PID 3 at priority 128. This observation does not by itself prove priority
was the only cause. No process priority change is part of the candidate.
The run is under ignored `build/audio-diagnostics/gshell-512-8/` and used
`OPL_QUEUE_512`, `IRQ_BUDGET=8`, driver CRC `8F0FDB`, combined size 8,183.

## Phase 2: process scheduling and predecoded comparison (2026-11-11)

### Controlled setup and verification

Private MAME 0.289 CoCo3H, 6309 native mode, 2 MiB, EOU Level II, 60 Hz;
separately copied boot DSK, test DSK and EOU/sample VHDs. Boot-disk OS9Boot
contains `KrnP2` edition 20, size 3,188, CRC `CA0AEB` and IOMan CRC `40D032`;
the host observer found that exact KrnP2 size/CRC in the active system DAT
at `$6A00`, checked driver module size/CRC, printed the eight live system DAT
registers, and checked process descriptor IDs plus process-mapped module
headers/names. The observed baseline producer was `cctopl`, priority 128;
the Shell launching GShell was priority 128, and in other tests GShell was
observed at 136–139. Local EOU definitions provide `D.Proc`, queue heads,
`P$ID`, `P$Prior`, `P$State`, `P$Queue` and DAT offsets. Matching KrnP2 and
runtime descriptor identities provides partial build validation; it does not
independently prove every D-page symbol or the actual KrnP1 code revision.
Do not extrapolate this mapping to another boot. Host samples happen at video
frame boundaries (~16.7 ms); values can change between samples. IRQ entry/
exit are read-only execution taps checked against the driver CRC and active
system task. I/O call duration, precise CPU mode shares, and maximum global
IRQ-disabled window were not measured.

The actual track source SHA-256 is
`2498665e2660e4dadeab123cebdae5edef8f6a88e0126dcde3fb7951079c4b98`.
A private predecoded prefix was generated by
`python3 scripts/prepare-opl-predecoded.py <local-track> <private-output>`:
1,933 OPL pairs through six source seconds plus a timed terminal, 9,672 bytes.
The generated file is private, SHA-256
`69ec6f3738ad11c3a7896b5bb61a7c89cca5b583c2be42f66b59ff27e29a50d2`.
The diagnostic `tools/opl-predecoded-probe.asm` reads that entire file into
11,011 bytes of process data and closes its path before opening `/opls`; after
the first IRQ it performs no track file reads and no VGM parsing. The 12-write
240-record driver was explicitly preloaded for both predecoded and streamed
comparisons. GShell was posted two emulated seconds after the first running
IRQ. Host taps log append attempts, selected OPL bus writes, IRQ entry/exit,
and process-queue samples; log entries are compact CSV and perform no guest
IRQ I/O. They are instrumentation and can alter host wall time. A separate
no-queue/bus-tap baseline still produced error 246 with GShell, but precise
performance overhead of every added tap remains unmeasured.

### Causal timeline: direct measurements and limits

| Relative emulated time | Streamed baseline observation | Interpretation |
| --- | --- | --- |
| 0.000 s | Driver starts with 240 entries; first OPL pair emitted. | Queue full; track initial events already incur service-budget delay. |
| 1.000 s | 720 pairs emitted; next source pair timestamp is 0.543 s; queue 174. | Next source write is already roughly 457 ms behind relative to the first write. Queued vs not-yet-published status of that specific pair was not captured. |
| 2.000 s | GShell command posted; queue 240. | GShell command starts; this is not yet proof of its disk or CPU cost. |
| 2.500 s | Queue 240, 1,111 source pairs emitted; next timestamp 2.485 s. | The queue still has reserve. |
| 3.000 s | Queue 155; 1,209 pairs emitted. | Due records continue to drain while producer is delayed. |
| 3.250 s | Queue 26; 1,338 pairs emitted. | Reserve is near exhaustion. |
| 3.404 s | Queue empty; driver state 3 and `E$NotRdy` 246. | 1,364/49,252 source writes matched before failure in this run. |

The predecoded buffer test followed the same schedule and also underruns at
3.404 s after first IRQ, with the same 1,364 source pairs. The producer was
observed runnable but not current for a sampled continuous span of at least
0.501–0.534 s in these runs; this is a sample-based lower bound, not the exact
dispatch delay. The queue drains while other processes run, so ongoing VGM
parsing and track reads are not necessary for the reproduced failure. This
does not establish that disk reads never add delay, nor identify every cause.

The first 481 register pairs are due at timestamp zero. With 12 writes/tick,
41 service opportunities are necessary: at least ~0.67 s for that burst on a
60 Hz scheduler, independent of producer delay. In the candidate full-track
capture the minimum observed address-to-data interval was 10 µs and minimum
observed data-to-next-address interval 54 µs, host timestamps rounded to about
1 µs. Those emulated values include software and scheduling and cannot prove
physical Mega Mini timing. The YMF262 data-sheet minimum of 32 master clocks
is about 2.24 µs at the assumed 14.318 MHz; 481 pairs cannot all be physically
simultaneous even at that lower bound. Source-starvation delay, ready-but-due
consumer backlog, and real bus timing must be measured separately; the present
capture does not expose each head deadline, so it cannot assign every late
write to one cause. Full-track diagnostic first-to-last output was 154.816 s
versus 154.772 s source duration, but that endpoint difference is not a
measure of each deadline or startup latency.

### Controlled six-second memory-prefix matrix

`Y` is decoded-record yield period; `R` is the F$Sleep argument on a full
ring. EOU source documents F$Sleep X=1 as a cooperative reschedule and X=2
as a timed sleep; this must be verified against the booted kernel's complete
revision before extrapolation. Priority is set only in the diagnostic process
via F$ID/F$SPrior; no kernel or other process is changed. All use 240 records,
12-write IRQ budget, preload the same driver, and launch GShell at +2 s.
Lateness is relative to first write/source tick; only emitted prefixes are
measured for failures. IRQ cost is host-tapped emulated time.

| Priority / Y / R | Ordered writes | Underrun | Max / p95 relative lateness | Longest sampled runnable-not-current span (lower bound) | Max IRQ time | GShell and independent work |
| --- | ---: | --- | --- | --- | --- | --- |
| 128 / 128 / 2 | 1,364/1,933 | FAIL at 3.404 s | 719 / 669 ms | 534 ms | 5.043 ms | Launch began; completion and independent work NOT TESTED. |
| 139 / 128 / 2 | 1,364/1,933 | FAIL at 3.404 s | 719 / 669 ms | 517 ms | 5.043 ms | Completion and independent work NOT TESTED. |
| 145 / 128 / 2 | 1,364/1,933 | FAIL at 3.404 s | 719 / 669 ms | 517 ms | 5.043 ms | Completion and independent work NOT TESTED. |
| 160 / 128 / 2 | 1,364/1,933 | FAIL at 3.404 s | 719 / 669 ms | 517 ms | 5.043 ms | Completion and independent work NOT TESTED. |
| 128 / 255 / 1 | 1,395/1,933 | FAIL at 3.588 s | 719 / 669 ms | 517 ms | 5.043 ms | Completion and independent work NOT TESTED. |
| 160 / 255 / 1 | 1,933/1,933 | PASS for this short prefix | 719 / 652 ms | 534 ms | 3.879 ms | GShell process observed; UI navigation and independent work NOT TESTED. |

The combined diagnostic is evidence of an interaction, not sufficient proof
for a policy change. The higher priority alone and changed yields alone did
not fix this workload. Memory prefix has larger process data (11,011 bytes)
than normal player data (1,988 bytes), plus identical driver data (1,529 bytes).
It covers only six seconds, not all source events. The kernel may still be
loading GShell from disk; only song I/O was removed from the active producer.

### Full-track candidate: rejected for now

An opt-in `OPL_PRIORITY_DIAG`/`OPL_FAST_YIELD_DIAG` build of the actual streamed
player implements priority 160, decode yield every 255 commands and retry
F$Sleep 1. It is a separate diagnostic module (`build/cctopl-priority-diag`,
CRC `E0A550`); driver remains the 12-write baseline CRC `7D546F`. In the
streamed + GShell run without another workload, it underruns after 2,744 of
49,252 ordered writes, at 8.928 s after the first IRQ. **FAIL.**

With a preloaded `countlong` process, three repetitions on the same MAME
configuration matched 49,252/49,252 writes without sampled underruns, while
the counter visibly advanced and GShell appeared. The executions were
emulator-deterministic with identical timestamps, not independent timing
jitter trials. The maximum relative write lateness was 728.48 ms, median
144.18 ms, p95 249.92 ms, p99 350.58 ms; 48,595 events were more than one
60 Hz tick late relative to first output. Maximum observed IRQ entry/exit was
3.878 ms, p95 1.927 ms; those are host-tapped emulated measurements. The
counter shared output with Shell and visibly wrote over the GShell screen;
GShell menu/navigation and a clean independent output window were NOT TESTED.
Stop/restart, signal/failure cleanup, cold/warm variations, physical hardware,
and fairness under unrelated interactive workloads were NOT TESTED.
Because the no-counter case fails and timing/fairness are unresolved, this
policy is **not promoted** to the normal player or user disk. The result with
the counter is a scheduling-sensitive experiment, not reliable completion.

For builds and exact diagnostic module hashes see ignored
`build/audio-phase2-evidence/SHA256SUMS`; saved raw captures, sampled queue
state and screenshots are in the same ignored directory. The observer changed
between earlier exploratory runs; not every historical capture has the same
instrumentation hash. Repeat all acceptance tests with frozen source, boot
images and a verified observer before comparing overhead or sub-ms results.

### Phase 2 reproducibility and idle control

`bash scripts/build-opl-phase2.sh` creates only ignored diagnostic modules:
`oplpre` and priority/yield variants, plus `cctopl-priority-diag`. It does not
stage or overwrite any disk. Generate the private prefix with
`python3 scripts/prepare-opl-predecoded.py /path/to/11_I_SAW.vgm /path/to/audio-eou-lab/predecoded.dat`.
Stage it as `/d1/predecode.dat` with the selected `oplpre` and the separately
loaded existing `oplpkg` on a **new isolated** RBF disk, with MAME stopped.
Boot copies of the original media, set `OPL_CAPTURE_DIR` to an empty ignored
output directory, `OPL_CAPTURE_PRELOAD='load /d1/oplpkg'`,
`OPL_CAPTURE_COMMAND='/d1/oplpre &'`, and `OPL_CAPTURE_GSHELL_AFTER=2` for the
same host observer and MAME configuration described above. Compare with
`OPL_CAPTURE_GSHELL=0` for idle and analyze with
`python3 scripts/analyze-opl-predecoded.py <private-prefix> <capture>/events.csv`
and `python3 scripts/summarize-opl-phase2.py <capture>/events.csv`. Avoid
reusing mounted images or committing source music and predecoded records.
The diagnostic track command above targets the fixed `/d1/predecode.dat` path.

The idle comparison completed all 1,933 prefix writes, sampled terminal state
2, and sampled no underrun. Its maximum relative lateness was 719.22 ms; p95
651.97 ms. The queue median was 240 and sampled minimum 1. With GShell +2 s,
the same default diagnostic stopped at 1,364 writes and sampled underrun after
3.404 s. This controlled pair supports a launch-dependent starvation result,
not a claim that all disk activity is eliminated. See the timing benchmark
for the full matrix and endpoint-drift calculation.

## Phase 3: paired transfer experiment (2026-11-11)

**Status: experimental, not integrated into cctopl and not a fix.** A
register-only two-event interface is compiled into the driver only with
`OPL_PAIR_DIAG`; the scalar interface is unchanged. It deliberately supports
only two adjacent ordinary writes at the same modulo-tick deadline. The call
codes `$90`–`$93` encode the two bank bits; the caller supplies the deadline
in X and register/value pairs in Y and U. No caller pointer is interpreted,
no address-space copy is performed, and no buffer can wrap through $FFFF.
The user process saves and restores its actual U across the call. The driver
accepts a bounded partial pair: X=2 on complete success; X=1 and Y=the second
append error on partial success, carry clear; first-append failure returns
X=0 with the normal OS-9 error in B/carry. It performs two individually bounded
scalar publication sections, leaving an IRQ opportunity between them. The
second event can fail if the IRQ consumes the first and the ring underruns;
the next operation must observe/report that failure. Markers use the old
scalar interface. Path ownership and the no-fork restriction remain unchanged.
This prototype is not a general buffer-copy batch and does not yet validate
arbitrary user buffers or support unrelated event timestamps.

The probe prechecks the private input record count and exact byte length before
playback, chooses a pair only when the next two records are ordinary writes
with the same deadline, and advances by the accepted count. A host-tapped
GShell run observed 38 partial pairs and 161 first-append rejections in a trace
started after module load; its ordered prefix had no loss or duplication before
underrun. This exercises backpressure; it does not exhaustively prove signal,
invalid-code, resource, cross-process, wraparound, or cleanup behavior.

The same private boot, six-second 1,933-write prefix, 240-record ring, default
producer priority/yields, GShell launch two seconds after first IRQ, and MAME
observer were used for A–D. The 16-write service is the existing bounded
consumer, not a newly validated safe cycle-budget design. It increments its
absolute tick even when overdue, leaves unserviced original deadlines in the
queue, and does not reset deadlines to actual output time. Thus backlog can
cause further lateness; processing is bounded by count, not measured cycles.

| Run | Transfer / per-IRQ cap | Matched writes | Underrun after first IRQ | Sampled runnable-not-current span, at least | IRQ p95 / max elapsed | Mean / max relative lateness |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| A | Scalar / 12 | 1,364 / 1,933 | 3.404 s | 534 ms | 1.927 / 5.044 ms | 257.4 / 719.3 ms |
| B | Pair / 12 | 1,420 / 1,933 | 3.688 s | 467 ms | 1.927 / 4.272 ms | 247.6 / 719.3 ms |
| C | Scalar / 16 | 1,364 / 1,933 | 3.404 s | 534 ms | 2.539 / 5.043 ms | 170.4 / 535.7 ms |
| D | Pair / 16 | 1,364 / 1,933 | 3.404 s | 567 ms | 2.539 / 5.043 ms | 170.4 / 535.7 ms |

Occupancy median/minimum from frame samples: A 240/8, B 240/3, C 235/8,
D 240/8. Sampling misses instantaneous empty occupancy. All four observed a
single underrun; all matched a prefix only. P95 event lateness was 669, 669,
485, and 485 ms respectively. Endpoint relative drift in each **different,
incomplete** prefix was 5.4, 21.7, 5.4, and 5.4 ms respectively; these are
not comparable full-track drift measurements. GShell was launched but directory
navigation and launching an app were NOT TESTED. No independent windowed
workload was installed; responsiveness/fairness are NOT ESTABLISHED. IRQ max
includes the failure/mute path, not solely one ordinary 12/16-write burst.
Frame samples are lower bounds on runnable delay, not maximum dispatch gaps.
MAME elapsed time is not an emulated instruction-cycle count and is not a
physical interrupt latency measurement.

For the complete private prefix (1,934 records including terminal), greedy
same-tick pairs require at least 1,009 transfer calls versus 1,934 scalar calls
without retries, a 47.8% theoretical call reduction for this input. Actual
retry-adjusted user CPU cost, OS-9 system entry/exit cost and events per CPU
cycle have NOT BEEN MEASURED. A separate host tap measured 1,420 successful
append-entry-to-unlock spans: median 115 microseconds, p95 116, maximum 119 in
emulated elapsed time. The entry tap precedes the CC save/mask and the unlock
tap precedes restoring CC, so this is a bounded-section proxy, not the exact
IRQ-disabled interval; failed entries and the full I$SetStt path are excluded.
These costs are still paid once per event in the pair design. Register transfer
itself requires no cross-map copy; no F$Move conclusion follows.

Build with `bash scripts/build-opl-phase2.sh` and
`bash scripts/build-opl-phase3.sh`. With MAME stopped and private copies in an
isolated lab directory, supply `OPL_PHASE3_LAB`, `OPL_PHASE3_OUTPUT` (new
absolute directory), `OPL_PHASE3_MAME`, `OPL_PHASE3_ROMPATH`, and optionally
`TOOLSHED_OS9`, then run `bash scripts/run-opl-phase3.sh`. The lab requires
boot.dsk, predecoded.dsk (containing `/d1/predecode.dat`), predecoded.dat,
eou.vhd and tracks.vhd; the script copies the test disk, runs cases serially,
and does not touch source music. It still writes to the provided boot/VHD
images as MAME normally does: they must be private writable copies, never
canonical media or files mounted elsewhere. Source module CRCs and offsets
are tied to the built binaries; abort if they differ. Raw first-run captures
are under ignored `build/phase3/{A,B,C,D,pair-profile}`.

The requested full streamed A/B/C/D, emulated cycle-by-cycle profile, verified
independent GShell interaction, repeatable full track, stop/restart, and full
corpus regression remain NOT TESTED. Since all four prefix candidates fail,
no promotion or long corpus regression is warranted. Next work must integrate
a safe multi-event interface with the real player, measure actual system and
producer CPU costs using verified runtime cycle instrumentation, and design a
bounded consumer that demonstrably reserves enough CPU for disk, IRQs, input
and GShell. A larger interrupt count alone improves the opening burst but does
not solve the observed scheduler starvation.

A second complete A/B/C/D prefix-matrix invocation reproduced the same four
write counts, underrun times and timing statistics exactly. Thus each case has
0/2 completed prefix runs and 2/2 underruns under these deterministic
conditions; the repeat is a reproducibility check, not independent timing or
interactive stress. The repeat used the checked-in runner after the optional
host-tap feature was added, with no optional taps enabled.

## Phase 4: CPU counter and producer wakeup (2026-11-11)

### Method and attribution limits

A **separate**, read-only-instrumented MAME binary exposes the HD6309
`device_execute_interface::total_cycles()` counter to Lua. The original MAME
binary was restored byte-for-byte. No guest kernel, vector, driver limit or
queue capacity was changed. The observer logs that counter at user-call,
driver, queue, port and IRQ taps. For approximately first IRQ +1.90 to +3.55 s,
a host read tap also records changes in current process pointer, active GIME
task, CC interrupt-mask bits, mapped physical block and module range. The
counter is the MAME CPU's actual running-cycle counter, not wall-clock
microseconds multiplied by a nominal speed. Conversion to seconds below uses
1,789,772 counter cycles/s as a display approximation.

Important limitation: the broad tap detects reads whose address is PC-1. It
can also see operand or data fetches, and it is not an exhaustive, proven
instruction-retirement trace. The files named `instruction-context.csv` and
`instruction-gaps.csv` therefore contain **fetch-like observations**. Long
intervals with no matching fetch, including many near `$FD75`, cannot safely be
assigned as executed code, interrupt masking, idle or CPU utilization. The
current process pointer can also transiently change during a context switch.
Task 0/1 is the active GIME DAT, not on its own a proof of all OS-9 privilege
transitions. Audio IRQ entry/exit and actual append/dequeue taps are more
specific, but these do not measure all non-audio IRQs or separate all kernel
entry/exit CPU cycles from preemption.

The observer matched the live module header/size/CRC footer to boot OS9Boot:
KrnP2 `$6A00–$7673`, CRC `CA0AEB`; IOMan `$7793–$81B3`, `40D032`; RBF
`$822B–$94B9`, `53B416`; SCF `$9DBB–$A538`, `3508DD`; VTIO `$A539–$B0C0`,
`156C70`; CoWin `$B30C–$D07C`, `3C70C2`. This is a module identity and DAT
check, not a complete independent proof of every kernel symbol. Process 3 was
`cctopl`, priority 128, primary module `$E000`, CRC `864FDD`, size 6,747;
process 2 was `Shell`, priority 128. The expected producer module and code
addresses were checked in its actual process DAT before user taps were enabled.
GShell's own process was not identified in the critical interval, so the
observations below concern **Shell launching it**, not attributed GShell code.

### Measured failure timeline

Baseline: private 6309/2 MiB EOU boot, 12-event consumer, default scalar
producer, GShell command posted at +2 s, DOOM `11_I_SAW.vgm`; first playback
IRQ at counter **111,581,940**. The trace matched 1,364/49,252 source writes in
order and driver underrun at **117,675,029**, or +3.404394 s. The following
queue counts and publication events are direct taps/snapshots; PC/module
attribution is subject to the fetch limitation above.

| Relative time | Direct observations and interpretation |
| --- | --- |
| +2.0 to +2.8 s | Producer published 75 records while consumer took 75; queue stayed near 240. IRQs continued. |
| +2.852573 s | Producer requested append; it returned carry/error because the queue was full. |
| +2.857601 s | `I$GetStt` returned state running and **Y=228 records**. An audio callback had freed 12 slots between the failed append and this result. |
| +2.857609 s | Despite the returned space, the producer called `F$Sleep(2)`; the queue subsequently drained. |
| +2.954–+3.355 s | Frame snapshots repeatedly found the producer descriptor on `D.AProcQ`, with `P$State=$C0` (`SysState|TimSleep` in this boot's definitions). These are sampled membership observations, not proof of a continuous runnable interval. |
| +3.0 / +3.1 / +3.2 s | Sampled queue counts were 155 / 107 / 51. The verified RBF range was observed under Shell's process identity with CC IRQ/FIRQ masks clear. |
| +3.404394 s | Consumer reported underrun with queue empty. Audio IRQs continued throughout. |
| +3.899633 s | The producer's traced sleep finally returned: **1,864,985 cycles** from call to return, approximately 1.042 s, including intentional sleep and later scheduling. The exact instant of wakeup or uninterrupted runnable interval is not established. |

During +2.0 to +3.5 s, 90 audio callbacks occupied 101,588 counter cycles
(~56.8 ms), about 3.8% of that window; this includes a failure/mute callback.
Verified-RBF/Shell/task-0/interrupt-masks-clear context intervals total
543,174 cycles (~303.5 ms), including any unobserved effects inside those
intervals. Approximately 966,000 cycles lay in fetch gaps over 1,000 cycles
last observed at `$FD75`; they are **unattributed**, not proof of idle or
interrupt-disabled execution. The trace supports disk/file-manager activity
and a long producer call-to-return gap; it does not prove why the scheduler
selected another process, establish complete IRQ/system-state costs, or show
that priority is immaterial in general. Earlier separate priority experiments
at 139/145/160 did not solve the prefix underrun.

### Experimental recheck, not promoted

`OPL_RECHECK_DIAG` adds six player code bytes and no process-data bytes. After
`I$GetStt`, a Y count below the existing 240-record capacity causes an
immediate retry instead of an unnecessary `F$Sleep`; a full snapshot retains
the old sleep. It makes no new OS call and has no IRQ masking. As with any
snapshot, queue state can change again before the retry. It is a narrow
backpressure-race experiment, not a general wakeup or scheduler fix.

Two deterministic clean-boot tests matched 1,374/49,252 writes, then
underran at +3.487834 s: ten more writes and 0.08344 s later than baseline.
In the directly observed race, baseline took 14 cycles from status return to
sleep call; recheck took 61 cycles from status return to the immediate append
call. It then used CPU to publish ten records: **this is not a measured net CPU
saving**. Across +2.0 to +3.5 s, 75 versus 85 records were published and audio
callback totals were 101,588 versus 104,732 cycles. The fetch-context RBF/Shell
attribution was 543,174 versus 518,975 cycles; these deterministic samples do
not establish interactive responsiveness or fair CPU allocation. P95 audio
callback cost remained 3,448 cycles. Baseline/recheck maximum relative prefix
lateness was 728.535/728.523 ms; prefixes differ, and neither result proves
whole-track timing. A third recheck run reproduced the same early behavior.
No GShell navigation, independent workload, full-track completion, restart,
invalid-file/cleanup test, or physical hardware test was performed. The
candidate is **FAIL for acceptance and not promoted**.

Build the recheck module with `bash scripts/build-opl-phase4.sh`. The
read-only MAME counter patch and `scripts/build-mame-cycle-observer.sh` require
an **isolated** already-Mega-Mini-patched MAME checkout; the builder refuses an
existing `coco` output to protect an existing binary. For each run, set
`OPL_PHASE4_LAB`, `OPL_PHASE4_DISK`, `OPL_PHASE4_OUTPUT` (new absolute path),
`OPL_PHASE4_MAME`, and `OPL_PHASE4_ROMPATH`, and execute
`bash scripts/run-opl-phase4.sh stream|recheck|scalar|pair`. Stage the selected
player, `oplpkg` and, for predecoded tests, `/d1/predecode.dat` on a private
disk with MAME stopped. The runner copies that DSK; boot and VHD inputs must
also be private writable copies and unmounted. `stream` expects the original
CRC `864FDD`; `recheck` expects `1BF90B`. Scalar/pair driver and probe CRCs,
module sizes and tap offsets are checked by the observer. The runner never
puts a candidate on the user's original disk. Analyze again with
`python3 scripts/analyze-opl-cycles.py <capture-directory>`; event-order checks
require the locally supplied private VGM.

Exact identifiers from these captures: original MAME SHA-256
`9c7156509154e7f0e0e04330a4db18d33ec6b6039d57d1ed43858cf884a8e543`;
cycle-observer MAME `b89824f1350ae07a97444c4ad8fa64963ddedc36fb86661d2af509c1d37b4272`;
private boot DSK `9a51adb8656b9f003c7f822352c291487362f1b4c43aac1a16672d5d2bcb4c40`;
normal `cctopl` `b945a33f970e8901c88b5e1a4be50377861a83aca84aa40b50143d1f4db8563a`;
recheck `d5f20e650335b061bdbe9a29546d4c82bd930bb6b4909215f981b542542e8111`;
12-write driver `c23968f8d960bde837c96ecf059b514ba67522e14727df83d387af2534371828`.
The VGM remains private; its SHA-256 is recorded in the Phase 2 section. Raw
captures and per-build source hashes are under ignored `build/phase4/`.

The host observer was extended during this investigation: earlier scalar,
pair and stream captures do not all have the final optional columns or user
return-value hook. Their corresponding raw files and MAME logs are retained;
the final observer hash in `build/phase4/SHA256SUMS` identifies the final
version only, not every earlier capture. The recheck runner smoke test used
that final version and reproduced the 1,374-write failure. Treat cross-run
sub-cycle differences as unresolved until all variants are recaptured with a
frozen observer; the counter-based medians above describe their named runs.

## Phase 5: wakeup, dispatch and deadline-aware experiment (2026-11-11)

### Verified EOU source and wakeup

The **actual live** kernel modules were matched by header, size, CRC footer
and selected instruction bytes. Krn is `$F000`, 3,805 bytes, CRC `9D89BE`;
KrnP2 is `$6A00`, 3,188 bytes, CRC `CA0AEB`; Clock is 517 bytes, CRC
`972B38`. On the private EOU VHD, `SOURCECODE/ASM/NITROS9/KERNEL/krn_beta5`
and `krnp2_ver101` and `SOURCECODE/ASM/NITROS9/CLOCKS/clock_6309` have those
same module identities. Their accompanying listings end with those CRCs.
The matching `fsleep.asm` is included by the KrnP2 listing. This establishes
that the inspected listing matches the identified binary, while not claiming
that every runtime byte was independently checksummed in memory.

That listing decrements the requested X: X=1 activates the caller immediately
and gives up its slice; X=2 inserts it into the timed sleep queue for one tick;
X=0 waits indefinitely for a signal. Return occurs when scheduled, not when
inserted on the active queue. The clock's timed-sleep routine at Krn + `$CCB`
returns immediately after the internal active-queue insertion; at this tap X
still holds the target descriptor. The host observer checked the live Krn
identity and instruction byte before installing the hook, checked X against
the producer's live descriptor, and captured the counter, current process and
queue state. It also hooked the matching KrnP2 sleep and F$Send entry points.
The task/map and read-tap limits in Phase 4 still apply.

Baseline without the silent workload, first audio IRQ counter 111,581,940:

| Counter | Relative time | Observation |
| ---: | ---: | --- |
| 116,696,409 | 2.857609 s | User calls `F$Sleep(2)` after status returned Y=228: 12 slots were already free. |
| 116,696,757 | 2.857804 s | Verified KrnP2 sleep entry, producer PID 3. |
| 116,696,880 | 2.857872 s | Timed sleep queue insertion has completed. |
| 116,725,713 | 2.873982 s | Clock has inserted the same descriptor on the active queue; Shell PID 2 is current, queue count 216. |
| 117,675,029 | 3.404394 s | Audio driver reports underrun. |
| 118,560,939 | 3.899379 s | Producer resumes inside KrnP2's sleep routine. |
| 118,561,394 | 3.899633 s | User returns from `F$Sleep`. |

The **active-queue insertion to kernel resume was 1,835,226 cycles**, about
1.0254 s, measured directly in this run. The clock wake was not merely
inferred from the return. No `F$Send` targeting the producer was observed by
the verified F$Send-entry hook while enabled, and sampled pending-signal bytes
were zero; these do not rule out signals before the observer attached or any
unobserved nonstandard path. Process identity at the wake was Shell, not a
proof that Shell ran continuously for the entire gap.

The race is in the user producer's full-queue path: a failed append causes
`I$GetStt` for state/occupancy, but the original ignores returned Y and sleeps
unconditionally. The IRQ can consume entries between the append and status.
The observed Y=228 is a fresh status result, not an asserted stale count.
The cooperative parsing budget (`F$Sleep(1)` after 128 OPL commands) and
terminal-drain sleeps are separate intentional policies. The sleep probe
hooks all four assembled player `F$Sleep` sites after identifying the
producer module; it records input X, sampled count/free slots, tick, last
published deadline, PC, signal/state, CC and return cycle. It cannot observe
calls before producer discovery; samples of `P$Signal` alone do not prove signal
receipt or absence.

### Policies and controlled OPL trials

Experimental C (`OPL_DEADLINE_DIAG`) retains the immediate recheck, adds a
bounded GetStat snapshot of driver tick and last published deadline, and when
full chooses `F$Sleep(1)` if the modular last-deadline horizon is <32 ticks or
already overdue, otherwise `F$Sleep(2)`. It never busy-waits, changes priority,
queue capacity, hardware delay or the 12-write IRQ limit. The producer uses
user-state OS-9 calls; the driver's two-word snapshot has a small saved-CC
critical section and no blocking call. The horizon is only the last queued
record's deadline, **not a guaranteed amount of safe playback**. The process
can be descheduled after any snapshot or inside any system call. Compared with
baseline, the experimental player adds 39 code bytes (6,786 total) and driver
adds 26 code bytes (1,428 total); process data remains 1,988 bytes and driver
static data 1,529 bytes.

Full streamed tests use fresh private media, GShell posted at first IRQ +2 s,
and the same nonprinting independent `silentprog` launched well before the
player. The host verifies its module CRC `E17842` and records execution of its
loop; it does not write on the GShell display. The whole **source track** is
selected, but every listed playback failed before completing it.

| Run | Policy | Matching prefix / 49,252 | Underrun after first IRQ | Worst relative prefix lateness | Independent probe |
| --- | --- | ---: | ---: | ---: | --- |
| A, A2 | Original | 1,366 each | 3.404394 s each | 728.562 ms | Loop observed before, during and after failure |
| B, B2 | Recheck-only | 1,365 each | 3.404400 s each | 728.524 ms | Loop observed before, during and after failure |
| C, C2 | Deadline horizon | 1,364 each | 3.404287 s each | 728.420 ms | Loop observed before, during and after failure |

The repeated emulator results were identical within each pair; they are
reproducibility checks, not independent timing-jitter experiments. The GShell
command was posted, but directory navigation, launching an application,
keyboard/mouse responsiveness, disk integrity, audible quality, stop/restart,
error/EOF cleanup and physical behavior were NOT TESTED. The earlier attempts
that launched the probe during player loading failed before GShell and are
retained separately as preliminary, not part of this table.

In A with the probe present, the producer entered an accepted `I$SetStt` at
+2.858504 s; publication completed at +2.859245 s, but the user call did not
return until +3.903186 s. B showed the same long gap inside a successful
I$SetStt. This is a separate failure mode from the incorrect-looking sleep:
sleep-only changes cannot guarantee producer progress once dispatched into
IOMan/driver work. In C, the queue was full at +2.845014 s, last deadline 203
and tick 170 (33-tick horizon), so its specified policy chose X=2. The clock
made PID 4 active at +2.856644 s with Shell PID 2 current and 228 queued; the
producer resumed in the sleep routine at +3.903572 s, **1,873,762 cycles
(~1.0469 s) later**, after underrun. Eligibility was measured directly using
the same verified kernel hook; no F$Send to that producer was observed during
its capture. This does not prove that a different threshold, notification, or
priority could never help another workload.

Without the independent process, A matched 1,364 writes and failed at
+3.404394 s; C matched 1,385 and failed at +3.504428 s. Phase 4 B matched
1,374 and failed at +3.487834 s. None meets acceptance. Direct callback p95 in
the silent-workload runs was 3,448 cycles in all three, including normal
service; maximum measured entry-to-exit varied with failure/mute paths and is
not a validated safe interrupt budget. The experiment incurs one extra
GetStat for each still-full horizon decision; its call/return times include
preemption. It does not demonstrate a net CPU reduction.

D combines the same deadline policy with the register-only pair API in the
**predecoded probe only**. With GShell +2 s and no independent process, the
six-second C probe delivered 1,395/1,933 writes before underrun at +3.588 s;
D delivered 1,364/1,933 before underrun at +3.404 s. Full streamed pairing
was not implemented or tested; neither short result is full-player success.
Detailed transfer counts and costs are in the timing benchmark.

### PSG separate regression

The shared producer source has the same unconditional status-to-sleep pattern
for PSG, but PSG uses a 256-entry ring and `F$Sleep(5)` on full rather than OPL's
240/2. The OPL diagnostic guards do not change the default PSG build; freshly
assembled baseline `cctirq` matched its preserved binary. A shared fix would
need chip-specific capacity and timing constants and independent regression.

Two original generated YM2149 VGM fixtures were run on CoCoPSG slot 2 with
GShell posted +2 s and the same silent process: a sparse 30 s track and a
dense 30 s track with two register writes per frame. The sparse run delivered
210/210 ordered source writes, no sampled underrun, but did not fill the queue.
The dense run delivered **3,603/3,603**, observed driver state 2 and later 4,
and no sampled underrun; the GShell process was observed and silent progress
continued. Its full-queue path made 365 observed `F$Sleep(5)` calls; three
entered with two free slots at the host snapshot. Thus the same race is
observable in PSG despite successful delivery of this fixture. Relative
first-to-last dense PSG write drift was 38.039 ms; max relative event lateness
38.117 ms. This is one deterministic run per fixture, and does not verify
GShell interaction, audible fidelity, other PSG files, stop/restart or complete
resource cleanup.

### Reproduction and status

`bash scripts/build-opl-phase5.sh` builds only ignored diagnostics. With MAME
stopped, stage the selected player as `/d1/cctopl`, matching driver plus
`opls` as `/d1/oplpkg`, and `silentprog` as `/d1/silentprog` on a fresh private
DSK. `scripts/run-opl-phase5.sh A|B|C` requires `OPL_PHASE5_LAB`,
`OPL_PHASE5_DISK`, `OPL_PHASE5_OUTPUT`, `OPL_PHASE5_MAME`, and
`OPL_PHASE5_ROMPATH`; set `OPL_PHASE5_PROGRESS=1` for the controlled silent
workload, and `OPL_PHASE5_OBSERVER` to `mame/opl-sleep-queues.lua` for verified
kernel taps. The lab boot and VHDs must themselves be private writable copies,
not canonical media and not mounted by another emulator. The runner copies the
DSK. For C/D predecoded probes, stage the matching `oplpre`, `oplpkg` and
private `/d1/predecode.dat`, then use `scripts/run-opl-phase5-prefix.sh C|D`.
For PSG, create original content with `scripts/make-psg-phase5-fixture.py`,
stage it as `psg30.vgm` with `cctirq`, `psgpkg` and `silentprog`, then use
`scripts/run-psg-phase5.sh`. Analyze with `scripts/analyze-opl-sleep.py`,
`scripts/analyze-opl-cycles.py` and `scripts/analyze-psg-csv.py`. Follow each
script's environment requirements; module CRCs/listing offsets are fixed to
the verified builds and must be updated together when code changes.

Player C CRC `6BC040`, driver C CRC `3C8187`, silent probe CRC `E17842`;
combined pair/deadline driver CRC `268350`; pair/deadline prefix probe CRC
`B7B959`. Raw private captures and exact SHA-256 identifiers are under ignored
`build/phase5/`. The trace observer evolved between early exploratory runs;
the stable matrix used the same functionality, and the kernel-wakeup observer
is a separate fingerprinted file. No candidate was promoted. The remaining
constraint is a measured one-second active-to-resume delay and long system-call
return delay, larger than this queue's workload-specific horizon. A system
service or IRQ-side wake alone is not justified as a solution without proving
dispatch, nonblocking ownership, signal coalescing/lost-wakeup handling, and
independent UI/disk progress.

The matching EOU `fsend.asm` checks the recipient's pending signal and can
return `E$USigP`; `fsleep.asm` checks/consumes a pending wake before queuing.
The [EOU Technical Reference](https://www.lcurtisboyle.com/nitros9/EOUDOCS/NitrOS-9_EOU_Level_2_Technical_Reference_Manual.pdf)
describes `S$Wake` as the signal-1 special case that does not invoke an
`F$Icpt` handler, and documents driver IRQ wakeup patterns. A signal can be
coalesced or consumed before a subsequent sleep; these tests do not establish
an atomic arm/recheck/sleep protocol or bound post-wake dispatch. No new
F$Send, signal handler, or IRQ-context OS call was added to this experiment.

## Phase 6: system-memory and transport feasibility (2026-11-11)

### Actual allocator snapshots

The matching EOU Krn `9D89BE` listing defines `D.SysMem` as a 256-byte map
with one marker per 256-byte system page and `D.BlkMap` as one marker per
8 KiB physical block. The host observer reads those maps using the system DAT;
it neither reserves memory nor changes the guest. It counts zero markers in
system pages `$20..$EC` and the actual physical block-map bounds. These are
instantaneous map observations, not a safe allocation recommendation. A
contiguous logical run can still fail if the allocator cannot establish the
needed system DAT mappings. Module identity, screenshots and full CSVs are
retained in ignored `build/phase6/`.

| Configuration / observed state | Free physical 8 KiB blocks | Free system pages (256 B) | Largest zero-marker system run |
| --- | ---: | ---: | ---: |
| 2 MiB, EOU Shell boot | 232 of 256 | 51 | 44 pages = 11,264 B |
| 2 MiB, GShell process observed, no player | 224 of 256 | 49 | 44 pages = 11,264 B |
| 512 KiB, EOU Shell boot | 40 of 64 | 51 | 46 pages = 11,776 B |
| 512 KiB, GShell process observed, no player | 32 of 64 | 49 | 46 pages = 11,776 B |
| 2 MiB, existing 240-record player plus silent probe, GShell launch +3.10 s | 206 of 256 | 39 | 38 pages = 9,728 B |
| 512 KiB, same player and workload +3.10 s | 14 of 64 | 39 | 39 pages = 9,984 B |

The last two samples are during launch, before the audio underrun; they do not
prove GShell has completed initialization. UI interaction, other modules and
future allocations can reduce or fragment the available space. In particular,
39 free pages are not a guarantee that a 39-page allocation will succeed.
The maximum **safe** reservation under arbitrary EOU workloads has not been
established on either RAM size.

The original full-length `11_I_SAW.vgm` was selected in new isolated MAME
runs with GShell posted at +2 s and the silent process started first. The
baseline 240-record driver underruns on both: 2 MiB matched 1,366/49,252
writes; 512 KiB matched 1,364/49,252. Both failed around +3.404 s. No full
track completion, interactive GShell navigation, stop/restart or resource
leak audit is claimed. The separate dense PSG test is summarized below.

### A quantitatively motivated larger-ring control

The measured `11_I_SAW` worst 1.5-second source window contains 945 writes,
so a 1,024-record scalar ring is a relevant **comparison**, without any IRQ
budget change. Its driver has 5,451 bytes of static data, versus 1,529 in the
240-record driver. It was loaded as a separate module (not bundled with the
player); the audio path did not start on either memory configuration.

Host taps matched Krn CRC `9D89BE` and its `F$SRqMem` entry/return bytes. On
2 MiB, PID 4 requested **5,451 bytes** and the call returned carry set with B
= **207 (`E$MemFul`)**: at entry the snapshots showed 46 free system pages,
44 contiguous and 227 free physical blocks. On 512 KiB the same request
returned error 207 with 46 free system pages, 46 contiguous and 35 free
physical blocks. The user-facing player displayed its generic RAM error; no
GShell launch was attempted because playback never started. These are direct
allocator-call observations. They show why zero page markers and large
physical capacity cannot alone predict successful system allocation. A
repeat with an additional tap at the verified Krn `$F9C8` branch observed the
same failure on both boots: the selected system DAT entry referred to physical
block 12, whose block-map marker was `$03` (`RAMinUse|ModBlock`). The matched
kernel listing requires that an already-mapped block's marker equal `$01`
(`RAMinUse`) at that point; its not-equal branch leads to `E$MemFul`. The
allocator returns rather than trying another logical run in that call. This
explains these observed failures; it is not proof that all other buffer
sizes, layouts or machine configurations fail. No 1,024-entry build was
promoted.

### Reproduction and limits

`bash scripts/build-opl-phase6.sh` builds the non-audio `/bcp` transport probe
and user test. The source names, module CRCs and checksums are captured in
`build/phase6/SHA256SUMS`. With MAME stopped, stage `blockprobe` and a package
containing `blockcopy-driver-v2` and `bcp` as `/d1/bcpkg` on a new private
RBF disk. Set `PHASE6_LAB`, `PHASE6_DISK`, `PHASE6_OUTPUT` (a new absolute
path), `PHASE6_MAME`, `PHASE6_ROMPATH`, optionally `PHASE6_RAMSIZE=512K`, and
run `bash scripts/run-phase6-block.sh`; use
`python3 scripts/analyze-phase6-copy.py <output>` for cycle spans. Inputs must
be private writable, unmounted boot/VHD copies; the runner copies the test
DSK. `scripts/run-phase6-memory.sh` records clean boot and GShell allocator
snapshots. `scripts/run-phase6-ring.sh` uses the isolated 1,024-entry scalar
control and `mame/phase6-alloc-capture.lua`. Use `scripts/analyze-opl-horizon.py`
and `scripts/analyze-opl-blocks.py` with locally supplied tracks; the latter
round-trips every event in memory and writes aggregate JSON only.

The non-audio guest probe and host format do not constitute a block playback
implementation. No 240-byte guest transfer, partial block queue, concurrent
producer/consumer handoff, full-track block playback, interactive GShell,
block stop/restart, or resource cleanup audit has been run. The proven next
step is an isolated block queue/consumer with measured allocation and lifetime,
not a claim that buffering alone fixes both timing and scheduling. Physical
hardware and full 512 KiB compatibility remain unverified.

## Phase 7: synthetic rolling queue scheduler evidence

The isolated `/roll` test ran three times each on clean 2 MiB and 512 KiB EOU
boots. Each run observed the exact RollProbe and rolltest CRCs, matched KrnP1
CRC `9D89BE`, passed guest checks and independently checked the emitted
consumer records. Sequence 0–7 then 9 was consumed with original timestamps
and bytes; sequence 8 was intentionally cancelled. The tests covered an
empty/full queue, partial acceptance of one out of three blocks, head and tail
wrap, malformed source range/count/bank/sequence/timestamp, normal cancel and
close/reopen. Sampled queue occupancy stayed 0–4 and the simulated consumer's
error count remained zero. Passing repeated deterministic emulator runs does
not establish independent scheduling diversity.

The consumer ran between submissions, but the trace observed **zero** IRQs
inside a 64-byte `F$Move` in all six runs. The one-owner invariant and
unpublished tail support a safety argument but do not replace a forced
interleaving test, shared/forked-path exclusion, signal/process-death tests,
allocation-failure tests, or a resource-leak/IRQ deregistration audit. The
probe did not launch GShell, run background work, test audio or measure user
responsiveness. Normal close/reopen is not proof of system resource return.

Reproduce with private writable, unmounted lab images and a cycle-counter MAME
build from `scripts/build-mame-cycle-observer.sh`; no song or ROM is included.
First run `bash scripts/build-phase7.sh`. With ToolShed `os9`, create a new
private RBF test disk while MAME is stopped, copy `build/phase7/rollpkg` as
`rollpkg` and `build/phase7/roll-test` as `rolltest`, and give both execute
attributes (`os9 copy` and `os9 attr -e -pe`). Set `PHASE7_LAB` to the private
boot/VHD directory, `PHASE7_DISK` to that private disk, `PHASE7_OUTPUT` to a
new absolute path, `PHASE7_MAME` to the cycle-observer binary, and
`PHASE7_ROMPATH` to the local ROM path. Run `bash scripts/run-phase7-queue.sh`;
repeat with `PHASE7_RAMSIZE=512K` and its own appropriate private lab copies.
The script copies the floppy, validates identity and analyzes the resulting
CSV. Never share writable mounted media among MAME instances. Captures from
this work are `build/phase7/{test-2m,test-512,repeat-2m,repeat-512,mask-2m,mask-512}/`.

Source SHA-256: driver `529d47d8a47f026e112a61c8b7bff613198bd1ef4678ca8a653f352924ec4dfe`,
probe `072b54da2472be55cf6d0a8c3a62dab891d5e35d8858d71a56e130ba7fb46491`;
module CRCs RollProbe `5A4A44`, rolltest `365413`, descriptor `68313E`.
The observer MAME SHA-256 is
`b89824f1350ae07a97444c4ad8fa64963ddedc36fb86661d2af509c1d37b4272`.

## Phase 8: interrupt windows and path lifetime

| Test | 2 MiB | 512 KiB | Evidence / scope |
| --- | --- | --- | --- |
| Natural IRQ after F$Move, before publication, artificially widened window | PASS fixture | PASS fixture | 30 IRQs, five older-record removals; no read of the unpublished tail. Trace is a timing-stretched diagnostic, not the normal driver. |
| IRQ during F$Move | NOT OBSERVED | NOT OBSERVED | Both runs show zero inside the 802-cycle call. The kernel's 211-cycle masked interval must not be treated as an injectable IRQ window. |
| Separate open; dup; close original; use duplicate; final close/reopen | PASS | PASS | Guest `ownprobe`; separate second open returned `E$DevBsy`. No concurrent shared-producer test. |
| Normal process exit with open/enabled path followed by reopen | PASS | PASS | Exit marker followed by successful `ownprobe`; not a forced kill or system resource accounting test. |
| Copy-boundary injection at every requested instruction, consumer removal interruption | NOT RUN | NOT RUN | Current IRQ handler normally runs with IRQs masked; no illegal forced entry was simulated. |
| Low memory, detach, path/module/IRQ allocation return, canaries, forced death | NOT RUN | NOT RUN | Acceptance remains open. |

The first attempt at the normal-exit follow-up mistyped the shell command and
timed out; the failed evidence is preserved under `build/phase8/exit-{2m,512}`.
`exit2-{2m,512}` delayed input until the shell was ready and passed. These
checks do not prove cleanup of the driver's static allocation or virtual IRQ.

Reproduce from private unmounted lab copies: run `bash scripts/build-phase7.sh`
then `bash scripts/build-phase8-consumer.sh`. Stage the needed modules on a
private RBF floppy with ToolShed `os9 copy` and `os9 attr -e -pe`: `rollpkg`
from Phase 7, `rolltest`, `ownprobe`, `exitprobe`, `obpkg`, and `obtest`.
For `delay`, use a *different* disk with `build/phase8/delayed-pkg` as
`rollpkg`; for `load`, use `build/phase8/long-test` as `obtest`. Set
`PHASE8_LAB`, `PHASE8_DISK`, `PHASE8_OUTPUT` (new absolute directory),
`PHASE8_MAME`, `PHASE8_ROMPATH`, and optionally `PHASE8_RAMSIZE=512K`, then
run `bash scripts/run-phase8-experiment.sh` with `delay`, `ownership`, `exit`,
`consumer`, or `load`. Run `python3 scripts/analyze-phase8-delay.py
<output>/events.csv` for the widened-window assertion. The observer checks
module size/CRC before interpreting PC offsets. Screenshots and traces are
preserved in ignored `build/phase8/`; repeat with separate private 512 KiB
and 2 MiB boot/VHD copies. Do not run simultaneous instances sharing media.

Module CRCs: normal queue `5A4A44`; delayed queue `A023A4`; ownprobe `9742B9`;
exitprobe `66164A`; OPLBench `7D3593`; obtest `D13D44` and long obtest
`BFBF31`. The delayed queue binary SHA-256 is
`858853eb8dec5e68c42f48da38f5dc02d5a86eb5312a658c21a65b2eea2ccb9a`.
The source SHA-256 for the consumer driver is
`9a403775ea9d72bc1d458442ca45e454b1ad29ce0d096209b3fcc814983ddb78`.
The cycle-observer MAME SHA-256 remains
`b89824f1350ae07a97444c4ad8fa64963ddedc36fb86661d2af509c1d37b4272`;
the queue observer verifies KrnP1 CRC `9D89BE`. New capture data include
`build/phase8/{delay-2m,delay-512,own-2m,own-512,exit2-2m,exit2-512}/`.

## Phase 9: boundary, canary and IRQ evidence

The actual EOU `krn_beta5.listing` on the private boot VHD, matched in separate
runs to loaded KrnP1 CRC `9D89BE`, locates `F$Move`'s 6309 loop at `$FB95`.
At `$FBBE` it masks IRQ and FIRQ, maps source/destination temporary blocks,
executes the `TFM` at `$FBC3`, restores the system mapping at `$FBC6`, and
unmasks at `$FBCA`. A 64-byte transfer wholly within one 8 KiB pair is one
such masked copy chunk; crossing an 8 KiB boundary may cause multiple chunks,
and long copies are split at 256 bytes. The previously traced `$FBBE` to
`$FBCA` instruction-entry span was 211 cycles. This is a *boundary span*,
not a direct observation of pending IRQ delivery, and excludes execution of
the final unmask instruction. IRQs cannot execute during the masked TFM; no
artificial nested IRQ was injected there. Pending-interrupt behavior directly
at either mask boundary and a 64-byte 8 KiB boundary split remain NOT TESTED.

A generated queue variant adds eight initialized canary bytes immediately
before and after its 256-byte slots and retains the interrupt-enabled
after-copy delay. On both 512 KiB and 2 MiB, the guest fixture passed; each
trace contains 163 stable canary observations, 30 IRQs in the widened
post-copy/prepublication window and five older-record removals. The analyzer
checked that none read the unpublished tail and that observed records were
0–7, 9 (8 intentionally cancelled). Canary checks are sampled outside the
F$Move mapping interval, so they cannot rule out a transient overwrite that
was later restored, damage outside the guards, or unexercised interleavings.
The IRQ-in-copy, forced-death, detach, low-memory, forked producer and full
memory/path/module/IRQ accounting tests remain NOT RUN. Normal duplicate and
exit results are those of Phase 8; queue safety acceptance remains OPEN.

A new host tap traces from the actual `$FEF7` IRQ vector instruction to the
first executed instruction after the kernel RTI, observing both `$FE22` and
other matched kernel return paths. For the Phase 8 12-write synthetic driver,
120 callbacks on 2 MiB gave vector-to-resume min/median 2,958, p95 3,860,
max 3,878 cycles; 119 on 512 KiB gave max 3,860. The matched 2 MiB rerun
checks KrnP1 CRC and vector/RTI opcodes. RTI-to-resume was 17 cycles. The
vector tap occurs **after** CPU interrupt recognition and register stacking;
these measurements include OS dispatch and return but are not full
arrival-to-return costs. They also include the normal clock and other poll
work; subtracting the 1,414-cycle audio-handler span does not isolate every
non-audio source. Other interrupt delay and total CPU use require a CPU-core
arrival trace and workload attribution.

Reproduce: set `PHASE9_BURST_VGM` and `PHASE9_WINDOW_VGM` to the private local
tracks, then run `bash scripts/build-phase9.sh`. Stage private, unmounted RBF
media with `guard-pkg` as `rollpkg` and Phase 7 `rolltest`; for replay use
`burst-pkg-12`, `burst-pkg-24`, `window-pkg-12` or `window-pkg-24` as
`obpkg`, with `burst-test` as `obtest`. Set the same `PHASE8_LAB`,
`PHASE8_DISK`, `PHASE8_OUTPUT`, `PHASE8_MAME`, `PHASE8_ROMPATH` and
`PHASE8_RAMSIZE` described in Phase 8. Run `bash scripts/run-phase8-experiment.sh
guard|irq|burst|window` with one mode (not literal pipes); for replay set
`PHASE9_DRIVER_CRC` to the matching CRC below. Analyze the result with
`scripts/analyze-phase9-{guard,irq,burst,window}.py`; burst/window analyzers
also require the corresponding private VGM as their second argument. Host
models are `scripts/analyze-phase9-deadlines.py <local-vgm>`. The runner
copies the test floppy but the provided lab boot and VHDs must already be
private, writable and unmounted elsewhere. Raw runs and generated material are
in ignored `build/phase9/`.

For these exact local sources: burst VGM SHA-256
`e99fa613217c31653c4131474a224026a8f1aedd05fe94f75376a8ce9c25b3a6`,
window VGM SHA-256
`6f7336343acd54de38fd95376c0aa64211df9cbdd8cf91316a658ab20bfb3e72`;
module CRCs: guarded queue `D01C60`, burst test `E8DFBE`, burst 12 `9CFE08`,
burst 24 `930F7E`, window 12 `EE6C93`, window 24 `95DD22`. Module hashes
and MAME build are reproducible with the build scripts; other track content
changes module identities and requires observer updates. Original production
binaries and source are untouched.

The Phase 9 `workload` mode uses `background-test` as `obtest` and the separately
assembled Phase 5 `silentprog`. Start it with the same `PHASE9_DRIVER_CRC` as
the corresponding window driver. The observer validates silentprog CRC
`E17842`, background-test CRC `C439E4` and the EOU kernel before its taps.
`python3 scripts/analyze-phase9-progress.py <output>/events.csv` verifies a
progress opcode during actual port writes. The GShell command is posted before
the replay; the screenshot is evidence of display only, not of interaction.

## Phase 10: timing sources, ownership and foreground limits

### Actual boot and timer audit

The loaded EOU Clock is 517 bytes, CRC `972B38`; the private EOU VHD's
`SOURCECODE/ASM/NITROS9/CLOCKS/clock.listing` identifies its IRQ service:
read GIME `$FF92` status, merge it into `D.IRQS`, treat bit `$08` as vertical
border, and dispatch the VIRQ countdown/poll path on that 60 Hz tick. Clock
initialization enables VBORD in the shadow `D.IRQER`; its `DoToggle` routine
also reads the shadow and toggles CART enable in hardware. `F$VIRQ` therefore
provides clock-tick scheduling, not a separate high-resolution timer. `F$IRQ`
is a system driver polling mechanism, not evidence that arbitrary FIRQ sources
or board-timer ownership are safe. KrnP1 CRC `9D89BE` and relevant vector
opcodes were verified by the MAME observer.

Read-only MAME save-state fields and OS shadow bytes sampled once per emulated
second in `timer-{2m,512}/timer-state.csv` during Shell/GShell and the adaptive
replay showed `$FF90=6C`, `$FF93=00`, and timer registers `$FF94:$FF95=09:00`;
`$FF91` was normally `00` and occasionally `01` for task selection. The GIME
hardware IRQ enable latch showed `$09`, while `D.IRQER` showed `$08` in these
samples, consistent with Clock's CART toggle behavior. The timer bit `$20`
was disabled in both sampled IRQ and FIRQ enable latches. The nonzero timer
reload and disabled interrupt do not prove the timer is unused: MAME's GIME
`timer_elapsed` also toggles its blink state, and a one-second sampler misses
transient users. Driver/module ownership, timer configuration changes, and
physical GIME behavior under all workloads remain unverified.

The MAME 0.289 GIME source models a 12-bit timer with fast ~280 ns or slow
~63.5 µs input and GIME-version-dependent reload offsets. This is model
behavior, not a direct measurement of the board. The Mega Mini manual lists
slot-16 `$FF40` interrupt mask, `$FF41` status, `$FF42` feature control,
`$FF43/$FF44` timer count and `$FF45` timer reset; timer source bit 7 feeds the
board's enhanced system and ultimately `/CART`/FIRQ. The available manual
does not establish timer clock, reload/acknowledgement details, safe concurrent
ownership or an EOU driver contract. The local MAME patch forwards slot 5 OPL
registers and slot 16 feature register only; it does not implement the board
timer or enhanced IRQ. The YMF262's own two timers share the audio device and
are a further unvalidated interrupt-routing candidate, not an independent
free OS timer. A higher-frequency driver was therefore NOT RUN.

### Adaptive experiment and foreground check

`scripts/build-phase10-adaptive.py` generates the preloaded Phase 9
`21_Inter` window driver with 500 reserved accounting cycles and 175 charged
per accepted event, with 2,500 spendable of a nominal 3,000. This is a static
software accounting estimate, not a read of elapsed cycles; current maximum is
14 writes per service. It avoids reentrancy by the existing EOU F$IRQ/VIRQ
context and does not install, reprogram or seize an independent timer. It
cannot prove an actual 3,000-cycle maximum under all branches or hardware.

Two runs per memory configuration, with a silent process and GShell command
before replay, preserved all 1,308 writes. Each 1.552 s observed write period
contained one independent process progress tick. A screenshot confirms the
GShell desktop during replay. The separate `gui-try1` and `gui-512` runs used
MAME joystick input overrides to move and double-click during replay, then
released overrides. The captures do not establish successful directory
navigation or disk access, nor window switching or application launch. Mouse
response time was not measured. These are attempted inputs, **not** a pass for
interactive GShell. GShell startup concurrent with the replay was not tested.

Trace attribution is limited to first IRQ-vector instruction through the
first post-RTI opcode; hardware interrupt assertion, recognition and stacking
before vector fetch are absent. For 94 busy adaptive callbacks in the 2 MiB
workload, vector-to-resume min/median/p95/max were 2,627 / 3,986 / 4,888 /
5,013 cycles; handler body max was 2,429. In the joystick-attempt run the
observed busy vector-to-resume maximum was 5,901 cycles. These spans include
other OS/poll activity; they are not solely audio cost or complete IRQ cost.
Over the write interval, sampled callback vector-to-resume spans occupied
14.26% of emulated cycles in the no-click workload. This includes unrelated
OS work inside those IRQs and excludes pre-vector stacking, other IRQs,
producer/parsing and foreground CPU, so it is not total audio or system CPU
usage. No candidate has passed the complete foreground or resource gate.

### Reproduction

With private, unmounted lab copies, set `PHASE10_WINDOW_VGM` to the local
`21_Inter.vgm`, then run `bash scripts/build-phase10.sh`. Build outputs are
private: the generated module embeds copyrighted source events and belongs
only under ignored `build/phase10`. With MAME stopped, stage `adaptive-pkg` as
`obpkg`, `background-test` as `obtest` and `silentprog` on a private RBF disk,
marking them executable with ToolShed `os9 attr -e -pe`. Use the existing
Phase 8 runner with `PHASE8_LAB`, `PHASE8_DISK`, a **new absolute**
`PHASE8_OUTPUT`, `PHASE8_MAME`, `PHASE8_ROMPATH`, `PHASE8_RAMSIZE` (`2M` or
`512K`) and `PHASE9_DRIVER_CRC=a46299`; invoke
`bash scripts/run-phase8-experiment.sh adaptive` (or `gui` for the attempted
input). Analyze `events.csv` using `scripts/analyze-phase9-window.py` with the
private source VGM, `scripts/analyze-phase9-progress.py`, and
`scripts/analyze-phase10-workload.py`. The runner copies only the test DSK;
boot and hard disk images must already be private and not mounted elsewhere.
The optional `timer-state.csv` contains sampled GIME latches/shadows without
reading the side-effectful guest IRQ-status register.

The source VGM SHA-256 is
`6f7336343acd54de38fd95376c0aa64211df9cbdd8cf91316a658ab20bfb3e72`,
adaptive module CRC `A46299` and SHA-256
`6f8a65087eeebce7a61fe7bd3772d795ad3aa301de69a19107ed4bc21256e71a`;
background-test CRC `C439E4`, silentprog CRC `E17842`, MAME cycle observer
SHA-256 `b89824f1350ae07a97444c4ad8fa64963ddedc36fb86661d2af509c1d37b4272`.
A different source changes the module identity and requires observer updates.

| Candidate source | Resolution / actual implementation | Ownership and current decision |
| --- | --- | --- |
| EOU VIRQ and its F$IRQ poll | One service per VSYNC tick; 60 Hz on these boots | Used experimentally with normal driver registration; too coarse for the measured burst. |
| Mega Mini programmable timer | Registers and `/CART` source are documented; timer clock and precise reload behavior not established in the available manual; local MAME device lacks it | Shared enhanced-FIRQ controls and EOU coexistence unresolved; NOT RUN. |
| GIME timer | MAME models fast/slow selectable sources and a 12-bit reload; actual observed reload `$900`, timer interrupt disabled at sampled instants | Shared GIME state, blink behavior and other users require an explicit ownership protocol; NOT RUN. |
| YMF262 timer 1/2 | Present on the sound chip; status is emulated, but physical board interrupt routing through the enhanced MPI is not | Chip register, IRQ routing and other-client conflicts unresolved; NOT RUN. |
| GIME horizontal-border or PIA/CART sources | Hardware signals exist, but no independently owned EOU scheduling service has been verified | Shared display, device and interrupt state; NOT RUN. |

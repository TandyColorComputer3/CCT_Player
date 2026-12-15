# Experimental Mega Mini OPL2/OPL3 IRQ player

This opt-in `cctopl` build extends the established background IRQ queue. It
does not replace `cctirq`, `cctgmc`, or Todd Wallace's `cctplay`. The hardware
output has **not** been tested on a Mega Mini MPI. Standard MAME has no Mega
Mini YMF262 emulation. The trace-only driver records the register/value
arguments at the OPL output routine; a separate production-driver run records
bus accesses without a cartridge attached. These prove parser, queue, and
bus-byte behavior, not audio, physical electrical timing, routing, pitch,
or physical compatibility. See
[OPL3-HARDWARE-VALIDATION.md](OPL3-HARDWARE-VALIDATION.md) for the current
physical test gate.

## Hardware and source format

The [Mega Mini manual](https://thezippsterzone.com/wp-content/uploads/2018/12/MEGAmini-manual.pdf)
specifies virtual SCS slot 5 (low MPI selection nibble 4), bank 0 address/data
at `$FF50/$FF51`, bank 1 at `$FF52/$FF53`, and reset at `$FF54`. The player
never resets the shared cartridge. The driver saves the live `$FF7F` selection,
changes only its low nibble for one address/data pair, then restores the saved
byte and incoming CC. It does not change the Mega Mini extended `$FF42`
audio-route register or CoCo PIA `$FF23`: physical testing uses the cartridge's
stereo jack. It neither owns nor uses an OS interrupt source on the cartridge.

The [YMF262 datasheet](https://www.bitsavers.org/components/yamaha/YMF262_199411.pdf)
requires at least 32 master clocks between address and data and between a
data write and the next write. The production backend inserts two `LBRN`
instructions after each address and data access. The code assumes the
Mega Mini's nominal 14.318 MHz YMF262 master clock, yielding about 2.24
microseconds per required gap; actual bus timing remains a physical test.
Bank 1 register `$05` bit 0 enables OPL3 mode; the driver writes it once
after initial mute and 4-operator-mask clear. OPL2 input selects compatibility
mode. An OPL2 source with an unexpected master-clock assumption may have a
different pitch on real hardware, which has not been measured.

Original `cct_os9.asm` handles VGM `$5A` (YM3812 bank 0), `$5E` (YMF262 bank
0), `$5F` (YMF262 bank 1), and CCT `$AA` (bank 1) as register/value pairs.
The existing CCT header types 1 and 2 identify OPL3 and OPL2. The new player
retains these bytes, their ordering, duplicates, and VGM waits (`$61`, `$62`,
`$63`, `$70`–`$7F`) through the shared fractional sample-to-tick scheduler.
It rejects mixed OPL clocks and dual-chip VGM headers. M3U uses the existing
playlist loader. This does not add a new CCT chip code.

## Implementation and cost

`OPLStream` uses the same 256-record, four-byte timestamp queue and 16-event
IRQ callback budget as the proven PSG/GMC variants. A 256-byte system-memory
sidecar stores each event's bank or FE/FF marker, leaving the full eight-bit
OPL register intact. Both producer and consumer promote the 8-bit ring index
to unsigned D before addressing the sidecar. A previous signed-B-index
version corrupted queue deadlines at index 128 and caused a real CCT stream
to underrun after a few seconds; the corrected version passed the long prefix
test below. Every accepted OPL pair remains an individual queue event. The
user process parses files and owns file mappings; the system driver owns its
queue, allocation records and IRQ registrations. The IRQ handler does no file
I/O or allocation. Normal completion and stop write a 55-pair silence
sequence: fastest release for 18 operators in both banks, rhythm off, then
key-off for nine channels in both banks. Each pair has its own short CC/MPI
critical section. Startup now performs one bounded `$FF54` initial-clear read
before mute and mode selection, with the live MPI setting restored. The trace
build skips physical writes and reset entirely.

Build with `bash scripts/build.sh` and `bash scripts/build-irq-stream.sh`.
ToolShed `os9 ident` reports valid OS-9 CRCs and reentrant modules:

| Module | Bytes | Data bytes | CRC |
| --- | ---: | ---: | --- |
| `cctopl` | 6,762 | 1,988 process | `C0AF4C` |
| `OPLStream` | 1,387 | 1,609 system | `BDF55D` |
| `opls` | 39 | descriptor | `B0CBE9` |

The combined `cctopl-standalone` is 8,188 bytes, under one 8 KB load block.
The driver is loaded automatically when the player opens `/opls`. The queue
adds 256 sidecar bytes relative to the PSG layout. A short production-driver
MAME run measured IRQ callback durations below; whole-track CPU utilization,
system-call count, and physical IRQ cost are **NOT RUN**. The trace-only
captures exclude actual `$FF50`–`$FF53` transactions. The
same relative tick scheduler has the short-wait quantization and floppy
clock-loss limitations documented in
[CLOCK-RELIABILITY.md](CLOCK-RELIABILITY.md).

## MAME trace results

Isolated `coco3h`, HD6309, 2 MB, EOU Level II, private floppy/VHD, MAME 0.289;
no OPL cartridge was attached. The observer taps the trace driver's
`WriteOPL` entry and compares its bank/register/value arguments with decoded
source events. Captures and authentic music are ignored local test files and
are not included in Git.

| Case | Status | Evidence and limit |
| --- | --- | --- |
| Generated OPL3 VGM, bank 0/1, repeated values, registers `$FE/$FF` | PASS | 9/9 source pairs reached the trace output in order; startup mode and 55-pair mute groups matched; first music-to-mute 1.00149 s for 1.000 s source wait; maximum relative event lateness 1.38 ms; IRQ/VIRQ detached. |
| Generated OPL2 CCT | PASS | 13/13 pairs in order; first music-to-mute 1.00132 s for 1.000 s source wait; maximum relative lateness 0.96 ms; IRQ/VIRQ detached. |
| Clean-boot two-track M3U | PASS | OPL3 VGM followed by OPL2 VGM: all 9 + 13 music pairs, two startup mode sequences and six 55-pair mute groups matched the decoded playlist exactly (466 trace writes, zero observer drops); IRQ/VIRQ tables empty. |
| Authentic `love.cct` OPL2 prefix | PASS for prefix integrity; timing limited | Of 71,479 decoded source pairs over 227.39 s, the corrected queue delivered the first 11,552/11,552 pairs in exact order through 39.68 s of source timeline, with zero observer drops or queue underruns. Across 2,382 active handler samples, queue occupancy was 139 minimum, 250.5 median and 256 maximum; the 16-event callback limit deferred work 307 times. Relative to the first music event, the last event was 51.74 ms late and the worst individual event 149.22 ms late. The Shell completed `mfree` during playback. Full natural completion is **NOT RUN**. |
| Graceful stop during authentic CCT | PASS | `cctstop 3` stopped the active producer; IRQ/VIRQ tables emptied; all 256 physical-allocation bitmap entries and 32 system-page entries matched the before-playback snapshot. Shell retained an unreaped dead child until its `W` command, which is a Shell bookkeeping issue. Physical OPL silence is **NOT RUN**. |
| Production OPL bus transaction in MAME | PASS for bus bytes | On a separate clean boot, the production driver emitted 235 complete OPL pairs: 470 writes at `$FF50`–`$FF53` and 470 MPI selection/restoration writes. Every port address and data byte matched the output arguments and all selections were `$F4` followed by restoration to the live `$FF` value. Minimum address-to-data spacing was 10.62 µs; median selection interval was 34.08 µs. IRQ/VIRQ tables emptied. There was no Mega Mini device on the bus. |
| Startup reset bus regression | PASS in MAME | A later production build added one `$FF54` read ahead of mute and mode writes. The host saw exactly one reset read and two additional MPI writes (`$F4`, restored `$FF`), then all 235 expected OPL pairs and 470 port writes in order. IRQ/VIRQ tables emptied. Actual YMF262 reset remains NOT RUN. |
| Physical OPL response, routing and audio | NOT RUN | Standard MAME cannot validate YMF262 reception, audible pitch, routing or electrical timing. |
| Human listening, WAV, musical pitch and stereo | NOT RUN | No emulated OPL device or physical Mega Mini was used. |
| Sustained floppy workload and CoCoSDC native access | NOT RUN | No OPL music timing claim is made for CPU HALT or native CoCoSDC I/O. |

The authentic CCT is a local test asset, not redistributed. A 256-byte-index
bug discovered by that run has been fixed. The trace capture records callback
states and events, but should not be interpreted as an audio waveform. The
production MAME bus run used the 13-pair generated OPL2 VGM: all 13 music
pairs matched, first music-to-mute was 1.00132 s for a 1.000 s source wait,
and maximum relative event lateness was 1.55 ms. Of 69 observed IRQ calls,
the median was 0.049 ms and the maximum (including completion mute) was
3.87 ms in emulated time. These are MAME bus costs, not measured physical CPU
utilization or YMF262 sound behavior.

The previously validated `cctirq`, `cctgmc`, `PSGStream`, and `GMCStream`
rebuilt byte-identically to checkpoint `3537be2`. The default `build/cctplay`
matches the original tracked `cctplay` SHA-256
`eabe6b6f3910ebd1af557f64b02c1fb1e1802a3a07a1bf134016b1a4a6792f36`.
Separate live PSG/GMC regressions in this OPL phase are **NOT RUN**; their
prior live evidence remains in the corresponding integration reports.

## Physical test package and procedure

`bash scripts/stage-opl-hardware.sh` creates ignored
`build/opl-hardware-test.dsk` after the build, refusing to overwrite a prior
image. It contains `cctopl` (standalone, automatically loads driver),
`cctstop`, quiet OPL2/OPL3 bank-0 tones, a separate bank-1 OPL3 tone, a
ten-second low-volume stop tone, an OPL2 CCT tone, and a two-track M3U.
Only transfer the generated image to private, unmounted test media. Do not
alter the EOU boot media or a shared CoCoSDC card. A separate physical copy
of a licensed or personally owned OPL track can be added for musical testing.

1. Fit the Mega Mini MPI to a CoCo 3/HD6309/2 MB EOU system. Connect its
   stereo jack to an amplifier at low volume. Confirm the MPI virtual-slot
   configuration and record the live `$FF7F` selection before playback.
2. Mount the private test disk through the appropriate EOU driver. Identify
   whether this is WD1773-compatible floppy emulation or native CoCoSDC
   `rbsuper/llcocosdc` access; test both separately if available. MAME floppy
   evidence does not establish native-command behavior.
3. Install `cctopl` and `cctstop` in the Shell command path with executable
   attributes, or `load` them from the test disk. From Shell run:

   ```text
   cctopl -l 0 /d1/opl3.vgm &
   cctopl -l 0 /d1/opl3b.vgm &
   cctopl -l 0 /d1/opl2.vgm &
   cctopl -l 0 /d1/stop.vgm &
   cctopl /d1/opl2.cct &
   cctopl -l 0 /d1/mixed.m3u &
   cctstop PID
   ```

4. Verify audible channel/key-on, envelope, rhythm and bank-1 behavior,
   correct pitch against the same source rendered by a known YMF262, silence
   at EOF and stop, and the immediate Shell prompt. While playing, use a
   counter, directory listing and small-file read; check keyboard response.
   Repeat under sustained WD1773 traffic only as a separate stress case.
5. Record timing, WAV from the Mega Mini jack, MPI selection before/after,
   driver/module list, IRQ registrations, free-memory pages, and response to
   repeated start/stop and forced `kill`. Reap completed background children
   with Shell+'s `W`. Reject release if any port byte, mute, restoration or
   cleanup check fails.

This is a **physical test candidate**, not a validated OPL3 release. The
production port transaction and silence sequence must pass on Mega Mini
hardware before broader testing or any audio-quality claim. Rollback is to
omit the opt-in `cctopl` package; existing player binaries remain available.

## Dense DOOM queue underrun (2026-11-10)

The user reported `cctopl: driver error` and error 246 on several DOOM VGM
tracks, including a foreground invocation. On a private MAME boot, the title
track reproduced error 246; a player code tap identified `PSG_QUEUE_FAILED`
with driver state 3 (underrun). Its first 465 OPL writes share timestamp zero.
A host observer recorded the 240-entry queue initially full, then losing
roughly 5–6 events per tick while the existing 16-event IRQ limit was reached.
The initial test emitted 571 of 1,337 source writes before underrun. This is a
queue throughput/backpressure result, not proof of a MAME OPL-chip problem.

In user context, the OPL producer now requests a cooperative yield after 128
rather than 32 decoded commands and, when a full running ring causes
backpressure, retries after an EOU one-tick sleep rather than four ticks.
Both changes are conditional on `OPL_IRQ`; PSG and GMC keep their existing
values. The producer is still interrupt-preemptible and checks aborts; the
IRQ budget, driver and interrupt masking are unchanged. Separate private
experiments found the one-tick retry alone and the larger decode budget alone
both still underrun on the title; the combination completed it. This is an
empirically bounded improvement, not a guarantee for all inputs or process
loads. No new work is done in IRQ context.

`bash scripts/build-irq-stream.sh` builds an 8,188-byte standalone package.
`os9 ident` reports good CRCs: `cctopl` `864FDD` (size 6,747, data 1,988),
`OPLStream` `D83014` (size 1,402, data 1,529) and `opls` `B0CBE9` (size 39).
The exact standalone SHA-256 is
`81c61232dee8beef05c8b91bee4783743abdf17d8e664e2c0b4d8a97e289fa04`.
Rollback: restore the OPL-specific comparison to 32 and retry sleep to 5, or
run the previously built player; the existing driver and descriptors are
unchanged. Never overwrite mounted disk images.

Tests used isolated 2 MB HD6309 EOU boots and MAME 0.289 with the experimental
Mega Mini device, private boot/test images, and private copies of user-supplied
tracks. `scripts/analyze-opl-bus-prefix.py` compared each source command stream
against OPL bus address/data pairs while virtual slot 5 was selected. Queue
state was observed at driver IRQ entry; records are in the ignored
`build/opl-underrun-evidence/` directory. Do not commit tracks, disk images,
or recordings. Relative lateness below compares each output time to the first
output write and each source timestamp to the first source write; it does not
include startup delay, and the host code/bus taps add overhead.

| Case | Status | Observed evidence |
| --- | --- | --- |
| DOOM title, background and a counter launched later | PASS for order/completion, timing limited | 1,337/1,337 writes in order, no observed underruns; maximum relative event lateness 1,026 ms and median 37 ms. The counter launch involved concurrent floppy access, and its contribution is not isolated. |
| DOOM `02_At_Do.vgm`, background with prelaunched `timeload` | PASS for order/completion and counter progress | 27,751/27,751 writes; no observed underruns; max/median lateness 527/90 ms. The counter was running before playback and the screenshots show it advancing during the period the driver was active. IRQ-entry queue minimum was one event. |
| DOOM `03_The_I.vgm` | PASS for order/completion | 42,477/42,477 writes; no observed underruns; max/median lateness 494/157 ms. IRQ-entry queue minimum one event. |
| DOOM `23_Sweet.vgm` | PASS for order/completion | 10,996/10,996 writes; no observed underruns; max/median lateness 268/76 ms. |
| Generated bank-0 and bank-1 OPL3 sustained VGM | PASS for ordered bus writes | Each emitted 13/13 source writes, no observed underruns, with maximum relative lateness 2.58 ms; host captured emulated WAV. Human listening is NOT RUN. |
| Generated OPL2 CCT, then VGM | PASS for ordered writes and restart | Each emitted 13/13 source writes in separate time windows, no observed underruns, with max relative lateness 1.69 ms. |
| Host Python tests | PASS | `test-irq-dense.py`, `test-irq-package.py`, and `test-irq-fidelity.py` passed (9 tests). |
| All other DOOM tracks, prolonged/concurrent stress, cctstop/fatal stop, physical Mega Mini | NOT RUN | Four of 23 tracks were tested. Queue minimum one under a counter, multiple budget overruns, and up to 1.026 s lateness leave substantial headroom and fidelity concerns. No general timing or release acceptance claim. |

A foreground run of the title with both experimental changes but without the
counter delivered all writes, no observed underrun, max relative lateness
598 ms; its initial 465-write burst spanned 484 ms. This makes the central
limitation explicit: the bounded 16-event-per-tick IRQ serializes dense
simultaneous writes and cannot meet their original deadlines. More ambitious
queue/producer work and timing measurements are required rather than increasing
the IRQ budget without measuring system impact. Human audio quality, physical
output, repeated starts, loop/playlist transitions, and cleanup under signals
need their own tests.

For manual testing, `build/opl-multitask-fixed.dsk` was staged separately with
this `cctopl`, fixtures, `cctstop`, `timeload`, and `cctfix`. Stop MAME before
switching a mounted floppy. Replace the previous `-flop2` argument with the
absolute path to that new image, keeping the user's sample VHD on `-hard2`;
then run `/d1/cctopl -l 0 /h1/vgm/doom/01_title.vgm &`. The new test disk
contains no copyrighted music.

## DOOM `11_I_Saw.vgm`: compatibility candidate (2026-11-10)

The user reported that `11_I_SAW.vgm` did not work and a second attempt showed
`cctopl: driver error`. The privately copied track is 161,482 bytes, SHA-256
`2498665e2660e4dadeab123cebdae5edef8f6a88e0126dcde3fb7951079c4b98`;
it has 49,252 OPL writes over 154.772 seconds and 481 writes at timestamp zero.
In isolated 2 MB HD6309 EOU MAME, the existing 16-write build underruns after
670 ordered writes. Two consecutive foreground attempts both reproduced error
246; a subsequent short sustain fixture ran and returned to Shell. This does
not by itself prove that all resources were restored or explain every failure
on the user's machine.

Private experiments changing only producer yield/retry settings to 255
commands/zero-tick retry did not prevent this underrun. Limiting the OPL
handler to 8, 10, 12 or 14 writes per serviced tick completed the entire
track in separate unloaded runs; 15 did not. At 12 writes, the maximum
relative write lateness was 729 ms and median 145 ms. This reflects additional
serialization of dense writes. A prelaunched `countlong` process visibly
advanced while the 12-write build emitted all 49,252 writes in order, and no
underrun was observed. The same 12-write driver also completed the previously
tested DOOM title and `02_At_Do` streams in order. A captured MAME WAV had
nonzero left/right OPL PCM during the track and silence at 270 seconds; human
listening and physical hardware remain NOT RUN. These measurements do not
establish performance under every workload, accurate sound timing, or reliable
cleanup after all failures.

`bash scripts/build-irq-stream.sh` now also produces the opt-in
`build/cctopl-12-standalone`, containing the normal producer and a 12-write
`OPLStream`. The normal 16-write build is unchanged. The compatibility package
is 8,188 bytes, module CRCs `cctopl` `864FDD`, `OPLStream` `7D546F`, `opls`
`B0CBE9`, and SHA-256
`d040b615beeb4173f6f36c4eb2301f0620214f76552d4a01a712d50d9573089a`.
Because both packages have the same OS-9 module names, use a fresh EOU boot
when switching between them; otherwise an already resident driver may be
reused. Roll back by booting with the previous 16-write floppy.

A separate ignored floppy `build/opl-multitask-compatible.dsk` contains the
12-write package as `cctopl`, plus test fixtures, `cctstop`, `cctfix`, and
`countlong`; it contains no copyrighted music. Stop MAME before changing
floppies, set `-flop2` to this disk and keep the user's sample VHD on `-hard2`.
The normal 16-write floppy remains available. Do not infer that the 12-write
candidate fixes all tracks or is on par with real hardware; improving the
producer throughput without increasing interrupt duration is still needed.

Run evidence is in ignored `build/opl-doom11-evidence/`: baseline and
compatibility bus captures, screenshots, and the compatibility WAV. All song
copies and user-supplied media remain private. Relative lateness is measured
from the first output/source write and excludes startup time. Reproduction and
comparison use `scripts/analyze-opl-bus-prefix.py`; host observer hooks may
influence wall time. Generated test suites `test-irq-dense.py`,
`test-irq-package.py`, and `test-irq-fidelity.py` passed (nine tests).

## GShell launch during DOOM playback (2026-11-10)

The user reported that `11_I_SAW.vgm` played with the 12-write compatibility
candidate and that `procs` worked, but the music stopped with an error as they
started GShell by typing `gshell`; the error was erased before they could read
it. This is separate from a GShell crash: the reported process was the player.

A separate isolated HD6309/2 MB EOU MAME run reproduced the sequence with the
same track and 12-write candidate. The host posted `gshell` at emulated time
110.01 s while audio was active. The capture at 113 s showed
`cctopl: driver error` and `Error #246 - Not Ready`; GShell subsequently
opened. The queue trace reached underrun state 3 with count zero and
`Unders=1` at 111.8 s, then stopped. The first 1,958 of 49,252 track writes
matched in order. The queue was full shortly before the command and then
fell to one entry while the handler was consuming due writes. This shows an
underrun concurrent with GShell launch, but does not isolate whether disk
contention, CPU competition, priority, or another launch action caused the
producer delay.

Two narrower experiments did not resolve it: preloading `gshell` before the
song still underruns, and reducing the handler to eight OPL writes per tick
also underruns. In another isolated run, posting `procs` before GShell led to
an underrun during `procs`; the user reported a successful `procs` invocation,
so outcomes depend on timing/workload and should not be generalized from one
run. These tests did not change the production or compatibility builds.

**Status: FAIL for the tested GShell-during-track scenario.** GShell opens,
but the music does not continue. Further work needs queue headroom and
producer/OS scheduling measurements under actual GShell and disk load, not
merely a lower IRQ budget. A larger bounded lookahead or a more efficient
producer/driver interface must respect system memory limits, interrupt latency,
error cleanup and the 8 KB module packaging constraints. Physical hardware,
other tracks, and a verified workaround are NOT RUN.

Ignored `build/opl-gshell-evidence/` contains the bus captures and the error
screenshot `direct/226.png`. The direct bus capture SHA-256 is
`fa1ec81ccd139998031f6b41bcec910ca9e347800f42aadd313f981959d52ca7`;
the error screenshot SHA-256 is
`30fbe3e4666e79f4eb80ed140b96e83e155711dbdb0ecb04ea279b315680ceda`.
The user's supplied track and images remain private and uncommitted.

# Playback owner and queue experiment

**Update.** The on-demand control below still reproduces error 207.
The [boot layout and timing results](OPL-MEMORY-AND-TIMING.md) cover
the subsequent two-block driver. The [stock EOU test](OPL-STOCK-BOOT.md)
tracks the later on-demand experiment and remaining limits.

The [existing stream](OPL-SCHEDULER-DIAGNOSTICS.md#phase-6-system-memory-and-transport-feasibility-2026-11-11)
ran dry during GShell launch. A 5,451-byte static queue driver failed to
attach even with 2 MB installed. The [measured 1.5 second peak](OPL-TIMING-BENCHMARKS.md#phase-6-event-density-blocks-and-64-byte-transport)
was 1,308 writes. Test one driver-owned 8 KiB physical block holding 1,600
five-byte OPL records. Keep the existing raw file parser and bounded IRQ.
A larger ring buys refill time. It cannot correct lost ticks or a burst that
exceeds the IRQ budget.

Only the experimental system driver may access that block. Allocate in
process context at open, publish complete records, stop before release and
release on close. For each access, guard the system window against code
overlap, save CC and the system mapping, mask IRQ/FIRQ around a fixed
five-byte transfer, and restore the map before any stack access. Follow the
system-task scratch-window convention used by EOU F$Move. No kernel call,
sound write, pointer to user memory, or loop while the window is borrowed.
Restrict this diagnostic to the matched HD6309 EOU MAME boot. Verify memory
return, bus order and progress under load before considering further use.

Use an isolated [foreground launcher](../tools/playback-owner-probe.asm) as a lifetime probe. A child receives
one file with zero repeats, opens the audio path itself, and owns cleanup.
Compare an early parent exit with a waiting parent. Observe process IDs,
the actual sound writes before and after exit, and a subsequent Shell command.
Compare one combined file with three separately loadable packages installed
on the same VHD. Keep private music outside Git.

## Packaging and lifetime

December 14, 2026. Headless [Mega Mini MAME 0.289](OPL-PARITY-SONG.md#mega-mini-mame-playback),
HD6309 native, NTSC, 2 MB unless noted, EOU 1.0.1, EmuDsk. These are
**bus, process and allocator observations**. Audio output was disabled.
The [contribution plan](UPSTREAM-IMPLEMENTATION-PLAN.md) lists the remaining work.

| Load unit | Module sizes in bytes | Program data / driver static | Result |
| --- | --- | --- | --- |
| Combined launcher, three drivers and descriptors, three workers | 24,426 | — | **FAIL** on OPL startup. Generic RAM message, zero writes, no verified allocator 207 here. |
| Launcher alone | 224 | 642 / — | **PASS**. Forks one worker by explicit name. |
| OPL control | 6,747 + 1,402 + 39 = 8,188 | 1,988 / 1,529 | **PASS** for load. Six static pages. |
| OPL block queue | 6,630 + 1,498 + 39 = 8,167 | 1,988 / 345 | **PASS** for load. Two static pages plus a physical block. Only 25 code bytes spare. |
| CoCoPSG | 6,973 + 1,089 + 39 = 8,101 | 1,987 / 1,350 | **PASS** for load. |
| GMC | 6,864 + 1,043 + 39 = 7,946 | 1,987 / 1,350 | **PASS** for load. |

ToolShed reported ten good CRCs. The experimental OPL worker shortens two
error strings to fit. Driver CRC `034C95`, worker `4CD875`, launcher `640DF7`.
The [block transfer](../tools/opl-block-ring.inc) uses system slot 5
(`$A000`–`$BFFF`, MMU `$FFA5`), unrelated to the MPI sound slot. It assumes
the system DAT image describes the live window. It rejects an overlapping
transfer routine or driver data. A matched PC trace observed zero mask or
restore discrepancies in 107,793 and 146,332 transfers on the two dense
runs below. This cannot establish safety with a physical NMI or another boot.

**PASS — single-file lifetime.** On the 251-write parity VGM, PID 3 forked
PID 4. Source writes began at 52.232 s. The launcher exited by 57.656 s,
PID 4 continued with parent 0, and Shell ran Echo at 67.185 s. The last
source write arrived at 69.254 s. PID 4 disappeared by 69.838 s. Waiting
for the child also delivered all 251 writes. Sending `S$Intrpt` instead
stopped after 96 writes with two complete terminal mute sequences. The
512 KB detach smoke test delivered 251/251.

Other detached runs delivered 210/210 PSG writes, 32,400/32,400 GMC bytes
and 7,267/7,267 OPL CCT writes. A short generated OPL2 CCT delivered 13/13
with a waiting parent. The full system-page markers, physical-block markers
and eight system MMU registers matched before and after each of these
Shell-only runs, including stop. No such equality is expected while new
windows remain open. Path counts, unexpected termination and all IRQ table
entries still need independent checks on this build.

## Dense OPL and error 207

For each run below, post `gshell` five seconds after the first source write,
then use its menu to place Calculator and Calendar. Switch to another Shell
with CLEAR and run `dir /h1`. The IRQ limit is 12 per tick. Lateness is
relative to the first matched write, excluding startup. A budget count
records callbacks with deferred work. It is distinct from an empty queue.

| File and queue | Ordered source writes | Underruns / budget count | p95 / max late | End drift |
| --- | ---: | ---: | ---: | ---: |
| Generated OPL, 240 | **FAIL** 2,344 / 32,400 | 1 / 0 | 8 / 9 ms | incomplete |
| Generated OPL, 1,600 | **PASS** 32,400 / 32,400 | 0 / 0 | 127 / 134 ms | +134 ms |
| 11_I_Saw VGM, 240 | **FAIL** 2,048 / 49,252 | 1 / 151 | 660 / 729 ms | incomplete |
| 11_I_Saw VGM, 1,600 | **PASS** 49,252 / 49,252 | 0 / 3,364 | 267 / 729 ms | +232 ms |
| 21_Inter VGM, 1,600 | **PASS** 67,083 / 67,083 | 0 / 4,852 | 356 / 737 ms | +281 ms |

The initial fixed-boot-time control stopped at 1,958 writes. Aligning
GShell to the music accounts for different startup delays. All five traces
matched startup mode and complete terminal mute groups. Maximum measured
driver IRQ entry to `OK` was 2.400 ms running and 3.794 ms at EOF on both
dense block runs. Including setup and mute, every one of the 49,474 and
67,305 address/data pairs selected MPI `$34` and restored `$33` on this
boot. A copy of the parity trace with the final bank 1 key-off removed
failed the mute check despite 251/251 matching source writes.
The Shell-only 11_I_Saw run also peaked at 729 ms late.
**Timing remains unresolved**, even when every write arrives.

**FAIL — concurrent directory access.** Both widgets were visible and
running. With the block queue active, the kernel returned 207 to Shell
PID 5 on a 512-byte `F$SRqMem` request. The screen showed “Process Memory
Full”. This repeated on both dense VGMs and the generated OPL workload.
Playback continued. The same Shell listed `/h1` after EOF with both
widgets still open. Calculator alone during playback and both widgets
without the player also allowed the listing. The earlier physical report
was a failure at **widget launch** on CoCoSDC. Its exact cause remains open.
See the [physical checks](LESSONS-LEARNED.md#physical-coco-verification-still-open).

## Reproduce on disposable media

Use LWASM, ToolShed, the patched MAME above, local ROMs and the private
boot images prepared by [the setup procedure](BASELINE.md#private-emulator-images-and-staging-disk).
Use fresh output paths under ignored `build/`. The [runner](../scripts/run-owner-probe.sh)
copies both boot images and installs all three packages on a separate
`/h1` image. It checks CRCs, package sizes and capture completion. Inspect
the [observer](../mame/owner-probe.lua) outputs separately for test results.

```sh
python3 scripts/make-owner-fixtures.py build/owner-fixtures
python3 scripts/make-opl-parity-song.py build/owner-fixtures/parity.vgm
bash scripts/run-owner-probe.sh build/detach d o build/owner-fixtures/parity.vgm
bash scripts/run-owner-probe.sh build/cancel s o build/owner-fixtures/parity.vgm
cmp build/detach/before.map build/detach/final.map
cmp build/cancel/before.map build/cancel/final.map
for variant in control ring
do
  OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_SECONDS=165 \
    bash scripts/run-owner-probe.sh "build/widget-$variant" d o build/owner-fixtures/opl.vgm "$variant"
done
python3 scripts/analyze-opl-bus-prefix.py --single-track build/owner-fixtures/opl.vgm build/widget-ring/bus.csv
python3 scripts/analyze-opl-bus-prefix.py --single-track build/owner-fixtures/opl.vgm build/widget-control/bus.csv
```

The last command should report an incomplete prefix and exit 1 for this
control. The same checker reports incomplete playback for an intentional
stop. Check `terminal_mute_ok`, process disappearance and the maps. Inspect
`run.log`, `ident.txt`, `calculator.png`, `calendar.png`, `directory.png`
and `final.png`. A click alone never counts as a launched application.
Use `OWNER_ACTION=calc` for one widget or mode `idle` with
`OWNER_ACTION=widgets OWNER_ACTION_AT=60 OWNER_SECONDS=130` for no player.
For the private tracks substitute the raw file and use 235 or 290 seconds.
Use `OWNER_LAYOUT=bundle` for the combined-package control.

**Rollback.** Omit the probe and `OPL_BLOCK_RING`. The normal
`bash scripts/build.sh` and `bash scripts/build-irq-stream.sh` outputs
matched the original `cctplay` and the three existing standalone packages
(12-write OPL control). All four `python3 scripts/test-irq-package.py`
tests passed. No boot modification or permanent driver installation.

**NOT RUN** on physical hardware. Before choosing a design, trace the
system-page and DAT demands through worker attachment, widget launches and
the next process creation. Check NMI safety, missed service ticks, audible
timing, counter and disk progress, and the cost of a real foreground
interface. The six-second launcher has no display or status channel.
Its `-l 0` input does not exercise finishing mid-loop or mid-playlist.

## System memory follow-up

Test an optional boot containing the same OPL driver and descriptor on a
fresh copy of the helper disk. Keep the original kernel and existing boot
modules byte-identical. On-demand linking occupied system slot 1 even
though its 32 page markers read as free. The allocator rejected the mapped
module when the next 512-byte process descriptor crossed into that slot.
Compare the same workload and verify the actual directory listing during
playback. Reject results where the player had already exited.

The first boot-packaged 2 MB run exhausted 1,600 records under Calendar
on the generated 360-write/s stream. At 104 s every sampled service saw
Calendar running. Test two contiguous physical blocks, still mapping only
one at a time. Alternate banks at each 1,600-record wrap. Preserve full
records and the original interrupt budget. Measure startup as well as
completion, since filling two blocks up front can delay the first note.

## Timing experiment design

Hold the working boot layout and two-block queue fixed. First change only
the NTSC deadline conversion. The emulator's 16.688 ms video interval
represents about 735.95 samples at 44.1 kHz. Compare 736 samples per
service with the nominal 735. Keep 735 and 882 as source wait lengths.
This calibration cannot replace missed ticks.

Next isolate the initial setup burst. The first melodic key-on follows
440 and 443 writes on the dense VGMs. After filling the ring, let the
producer request small groups of zero-deadline register setup through
SCF before starting tick zero. Leave the first possible key-on, rhythm
enable, marker or later deadline queued. Keep the 12-write IRQ bound.
Report both first-write and first-key timing, command latency, exact
source order and terminal mute. Keep this experimental until heard.

At 16 writes the dense running callback reached 3.209 ms. Test copying
eight complete records at once into driver storage, with a one-record
fallback at a bank boundary or near the tail. Count continues to include
prefetched records. Compare IRQ time and the longest mapped interval.

After the first key-on, the two sources contain bursts of 60 and 62
writes at one sample. At 16 writes per tick, even an otherwise idle
driver needs four services. Test a bounded assist in the owning SCF
process when the IRQ reports deferred work. It may consume only writes
already due on the serviced clock. Recheck under saved CC for each
record, release between writes and leave markers and the last record
to IRQ. Measure the added critical section, queue depletion, bus order,
clock drift and foreground progress against the cached driver.

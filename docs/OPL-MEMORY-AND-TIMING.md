# Error 207 and dense OPL playback

December 14, 2026 · Research branch · HD6309 native, NTSC, 2 MB,
EOU 1.0.1, EmuDsk, patched [Mega Mini MAME 0.289](OPL-PARITY-SONG.md#mega-mini-mame-playback).
**PASS** for concurrent directory access and ordered playback on the
disposable boot below. **FAIL** for the original on-demand memory test.
**NOT RUN** on the physical CoCo. Keep this out of the upstream build.

See the [subsequent stock EOU test](OPL-STOCK-BOOT.md) for the same workload
without adding modules to OS9Boot and the [fresh launch results](OPL-STOCK-BOOT.md#fresh-launch-after-eof).

## Error 207

1. **Reproduce.** Five seconds after the first source write, launch
   GShell. Place Calculator and Calendar, switch to Shell and run
   `dir /h1`. In the [on-demand experiment](PLAYBACK-OWNER-PROBE.md#dense-opl-and-error-207)
   both widgets were running. Shell showed “Process Memory Full”.
2. **Trace the request.** The [read taps](../mame/owner-probe.lua)
   check Krn CRC `9D89BE` before observing `F$SRqMem` at `$F82E/$F87E`
   and the rejection at `$F9C8`. At 115.705 s, PID 5 requested 512 bytes
   for process creation and received 207. The Calendar snapshot had 198
   free physical blocks. Of 33 unmarked system pages, only page `$40`
   lay above slot 1. The request crossed into `$2000–$3FFF`, where the
   linked driver started at `$39E6`. The system DAT mapped block `$0D`.
   `FAllimgTarget` rejected its marker `03` where it needed `01`.
   [Earlier allocator evidence](OPL-SCHEDULER-DIAGNOSTICS.md#phase-6-system-memory-and-transport-feasibility-2026-11-11)
3. **Change placement first.** The [runner](../scripts/run-owner-probe.sh)
   appends only `OPLStream` and `opls` to a private copy of OS9Boot.
   It compares readback with the original modules plus those two files
   and checks all of kernel track 34. The worker loads separately from
   `/h1`. Both dense files passed the directory test with the original
   1,600-record queue. No kernel or shared media changed.
4. **Then cover refill stalls.** In that layout the 360-write/s fixture
   ran dry at 19,411/32,400 during Calendar. All 60 callbacks in second
   104 saw Calendar current. [RingOpen and RingClose](../tools/opl-block-ring.inc)
   now request and release two contiguous 8 KiB blocks together. Each
   bank holds 1,600 records. Only one is mapped during a copy. This adds
   about 2.3 s of initial fill on the dense files.

With the assisted build and 11_I_Saw, PID 6 got its 512 bytes at `$3800`.
PID 9 then obtained pages `$37`, `$36`, `$35`. The listing appeared with
both widgets and the worker live. The generated file passed at 2 MB and
512 KB with 32,400/32,400 writes. Only **four physical blocks** were free
at the 512 KB Calendar snapshot.

## Dense timing

Follow a wait from [PSG_CLOCK_WAIT](../tools/psg-irq-scheduler.inc) to
[IRQ](../tools/psgstream.asm). Source waits remain 735 and 882 samples.
The measured 16.688 ms NTSC period gives about 735.95 samples per service.
Using 736 for deadline conversion reduces cumulative drift. It cannot
recover a missed interrupt.

Each row adds one change to the two-block test. Values are milliseconds
for **11_I_Saw / 21_Inter** under the same widget workload. The first two
columns of measurements include setup. The last two use the first melodic
key-on as time zero and cover every subsequent source write.

| Configuration | Max late from first write | End drift from first write | p95 from key-on | Max from key-on |
| --- | ---: | ---: | ---: | ---: |
| Nominal 735, cap 12 | 729 / 737 | +232 / +281 | −337 / −248 | 127 / 134 |
| Calibrated 736 | 729 / 737 | +15 / +14 | −506 / −479 | 127 / 134 |
| Prime setup | 289 / 319 | +146 / +148 | 94 / 116 | 158 / 185 |
| Raise IRQ cap to 16 | 255 / 270 | +146 / +148 | 72 / 86 | 124 / 136 |
| Cache eight records | 237 / 251 | +128 / +129 | 72 / 86 | 124 / 135 |
| Assist from SCF | **217 / 164** | **+129 / +116** | **35 / 33** | **104 / 62** |

- **Setup.** The initial 440 / 443 writes delayed key-on by about 602 ms.
  The driver then caught up, producing the negative values above.
  `OPL_PrimeSetup` handles zero-deadline setup before tick zero in groups
  of 16. It stops at a possible note, rhythm enable, marker or later tick.
  The assisted run took 113 / 102 ms from first source write to key-on,
  about 6.0 / 6.4 s from first observing the forked worker.
- **Cache.** `RingPeek` copies eight committed records when contiguous,
  otherwise one. They remain counted until consumed. This reduced peak
  running IRQ time from 3.209 to 2.574 ms at cap 16.
- **Assist.** Up to 60 / 62 writes share one timestamp after setup.
  When IRQ runs out of budget, `OPL_AssistDue` can deliver up to 16
  already-due writes after append or during drain. It rechecks each
  record under saved CC. Only IRQ advances the clock. SCF delivered
  21,811 / 33,000 writes. Deferred callbacks fell from 2,141 / 3,282
  to 950 / 1,381. At cap 12, assisted peaks were 137 / 84 ms from key-on
  with a shorter 2.034 ms running IRQ.

**Observed limits at cap 16.** All 49,252 / 67,083 writes matched in order
with startup and terminal mute intact, zero underruns and +15.56 / +13.79 ms
end drift from key-on. Peak driver IRQ entry to `OK` was 2.730 ms running
and 3.746 ms at EOF, rounded up. The assist body reached 294 µs and the
mapped interval 75 µs. These exclude surrounding instructions. Across
55,414 / 75,473 copies the taps saw no missing mask at map entry or wrong
restored slot. All 49,474 / 67,305 OPL pairs selected MPI `$34` and restored
`$33`. Interrupt latency, physical NMI safety and audible fidelity remain open.

## Cross-checks

- **PASS** for foreground parity (251/251) then detached 11_I_Saw
  (49,252/49,252) on one boot with both widgets and a visible listing.
  The maps matched before and after parity. GShell timing varied slightly
  on replay. Maximum lateness from key-on was 106 ms.
- **PASS** for cancellation after 3,044 ordered writes, mute, process
  disappearance and restored maps. A separate cancel and replay on one
  boot delivered the entire second track and restored maps. In 48 kHz
  WAV captures the final stereo pair was active during playback and zero
  in one-second windows at 69 s after a stop near 68 s and at 244 s after
  natural completion near 240 s. Human listening is **NOT RUN**.
- **PASS** for OPL2 CCT (13/13) and COMITEK.CCT (7,267/7,267) with
  restored maps. During a separate dense run the visible counter advanced
  from 0003 to 0017 in 15 consecutive one-second screenshots. This covers
  a 14-second interval. Mixed playlists and forced termination remain open.

## Reproduce and roll back

Use the [probe prerequisites](PLAYBACK-OWNER-PROBE.md#reproduce-on-disposable-media)
and fresh paths under ignored `build/`. The generated workload is silent.

```sh
python3 scripts/make-owner-fixtures.py build/opl-test
track=build/opl-test/opl.vgm
OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_SECONDS=165 \
  bash scripts/run-owner-probe.sh build/opl-demand d o "$track"
OWNER_LAYOUT=boot OWNER_TIMING=assist OWNER_BUDGET=16 \
  OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_SECONDS=165 \
  bash scripts/run-owner-probe.sh build/opl-assist d o "$track"
python3 scripts/analyze-opl-bus-prefix.py --single-track "$track" build/opl-assist/bus.csv
```

For the private VGMs substitute the raw file and use 235 / 290 seconds.
Compare `OWNER_TIMING=nominal|calibrated|prime|cache|assist` and
`OWNER_BUDGET=12|16`. Use `OWNER_BLOCKS=1` for the short queue,
`OWNER_RAM=512K` for the smaller machine or `OWNER_WAV=1` for audio.
`OWNER_WARMUP=1` adds parity first. Allow 30 more seconds and analyze the
second song with `--after 76`. For cancellation use mode `s`,
`OWNER_HOLD_TICKS=961` and omit widget actions. The checker exits 1 for
the intentional short prefix. Verify mute and compare `before.map` with
`final.map` on Shell-only runs.

Inspect `alloc.csv`, `service.csv`, `run.log`, `calendar.png` and
`directory.png` together. Confirm overlapping live processes, actual
listing and ordered writes. Check `ident.txt` against the assisted build.
OS9Boot grew from 33,300 to 35,114 bytes. Driver 1,775 bytes, data 386,
CRC `B3343A`. Descriptor 39 bytes, CRC `B0CBE9`. Worker 6,682 bytes,
data 1,988, CRC `1CBC81`.

To roll back, omit the probe and use the original boot and regular builds.
No installation persists. Before choosing packaging, repeat the
[physical CoCoSDC checks](LESSONS-LEARNED.md#physical-coco-verification-still-open).
The reported physical 207 happened at widget launch. Its cause is unverified.

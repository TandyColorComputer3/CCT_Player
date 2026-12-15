# Stock EOU playback and errors 207 and 237

**PASS in MAME, December 14, 2026.** With the opt-in low placement, a
new player starts after the previous one exits, with the same Calculator
and Calendar still open. Both foreground and detached launches worked.
The boot floppy and startup stayed unchanged. **NOT RUN** on the physical
CoCoSDC. This is a research launcher for one OPL track.

The [dense timing follow-up](OPL-DENSE-TIMING.md) keeps this placement and changes only the test driver.

## Fresh launch after EOF

The old paged control **failed at `I$Open /oplp`**. The launcher returned
237 at 162.501 s, before the second installer could request its ten pages.
The [observer](../mame/owner-probe.lua) checked the launcher bytes and
read carry and B on return from the call. It also recorded the kernel's
system DAT separately from the GIME mapping.

| Before the second command, 2 MB | Original paged control | With `OWNER_LOW=1` |
| --- | ---: | ---: |
| Unmarked system pages | 39 | 39 |
| Free physical 8 KiB blocks | 214 | 215 |
| Pages occupied in slot 1 | `$39–$3F` | None |
| System DAT word for slot 1 | `$002F` | `$333E` (free at boot) |
| Second open | 237 | Success |

A driver link needs a whole 8 KiB slot. Seven pages still in use by the
desktop prevented OS-9 from returning slot 1 after the old service exited.
Opening the widgets **before any player** exposes the other constraint.
The driver can link, but only seven high pages are free even before setup.
The old 2,478-byte request then fails with 207.

### What changed

1. Start at [OPL_Setup](../tools/opl-parent.inc). While the driver is
   linked, [OPL_BootStat](../tools/opl-paged.inc) installs a 249-byte
   [startup routine](../tools/opl-low.inc) in one system page. It checks
   that the launcher and driver share one physical block. The launcher
   keeps that block loaded when it closes the installer path.
2. In detached mode, fork the waiting copy **after** closing the path.
   Forking earlier cost two pages and made even the one-page request
   fail with 207. The installer or its direct waiting child can start the
   service. The temporary entry checks the caller's module mapping and
   both dispatch entries before removing itself.
3. `F$SRqMem` searches downward. On this boot the longest free run above
   slot 1 is twelve pages. Request 22 pages and immediately return the
   upper twelve with `F$SRtMem`. The ten pages left below `$4000` keep
   the high addresses available for longer-lived desktop allocations.
   There is no relocation of another process's data.
4. `StubCopy` uses `F$LDAXY` for each byte from the pinned driver block.
   The kernel restores the mapping between reads. In the generated run,
   about 0.41 s elapsed from the allocation to the next fork request.
   This work happens once before playback. The normal `OPL_Begin` installs
   playback at its final address. The kernel returns the startup page.
   The existing worker and release path are unchanged.

### Evidence from separate launches

On a generated detached pair the first service occupied `$3600–$3FFF`.
At 146.04 s it finished. At 159.00 s the waiting parent, worker and
service were gone. GShell PID 3, Calculator PID 8 and Calendar PID 9
remained. A new Shell command installed the second service at
`$2B00–$34FF`. Directory processes ran at 117.016 and 175.024 s during
the two tracks. Screenshots showed both widgets and both directory
listings. The second track ended at 257.00 s.

The [checker](../scripts/check-stock-opl.py) verified separate ordered bus
captures, startup and terminal mute, zero underruns, matching service code,
and restored IRQ/VIRQ, service and system DAT tables between launches and
at final exit. System pages, physical block markers and MMU bytes matched
exactly before and after the second invocation with the widgets still open.

| Two detached launches, 2 MB | Writes per launch | Peak lateness from first write, first / second | Peak from first melodic key, first / second |
| --- | ---: | ---: | ---: |
| Generated, silent | 32,400 | 39.1 / 32.0 ms | No key-on |
| 11_I_Saw | 49,252 | 199.1 / 136.8 ms | 103.9 / 43.8 ms |
| 21_Inter | 67,083 | 156.2 / 135.2 ms | 67.7 / 45.6 ms |

**PASS** also for the generated foreground restart, a first-ever detached
launch with the widgets already running, and two generated detached runs
at 512 KB. Only two physical blocks remained at the 512 KB widget snapshot.
A planned repeat also passed, but cannot demonstrate a fresh launch.

**PASS** for interrupt and forced worker death at 3,581 ordered writes
with terminal mute, full 49,252-write relaunch after the kill, and injected
VIRQ failure with no playback. These tests restored the pre-launch maps
and tables. **Limitation** — a competing open during active playback
now returns 237 in place of 250 because the running service occupies
slot 1. The first player still delivered all 251 parity writes and muted.
The installer cannot recover a slot already occupied by unrelated work.
Killing the launcher during handoff or losing both owners is unverified.

### Reproduce the restart

Use the [disposable media prerequisites](PLAYBACK-OWNER-PROBE.md#reproduce-on-disposable-media).
Use new output directories. Only the test VHD receives the new modules.

```sh
python3 scripts/make-owner-fixtures.py build/restart-fixtures
track=build/restart-fixtures/opl.vgm
export OWNER_LAYOUT=paged OWNER_TIMING=assist OWNER_BUDGET=16
export OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_SECONDS=285 OWNER_REPLAY_AT=159
OWNER_LOW=0 bash scripts/run-owner-probe.sh build/restart-control d o "$track"
# Expected failure on the second I$Open
python3 scripts/check-stock-opl.py --fresh "$track" build/restart-control
for mode in w d; do
  run=build/restart-$mode
  OWNER_LOW=1 OWNER_REPLAY_MODE=$mode bash scripts/run-owner-probe.sh "$run" d o "$track"
  python3 scripts/check-stock-opl.py --fresh "$track" "$run"
done
unset OWNER_LAYOUT OWNER_TIMING OWNER_BUDGET OWNER_ACTION OWNER_AFTER_WRITE OWNER_SECONDS OWNER_REPLAY_AT
```

Inspect `calendar.png`, `directory.png`, `replay.png` and, for detached
playback, `replay-directory.png`. Compare `before-replay` and `final`
files with suffixes `.map`, `.dat`, `.svc` and `.irq`. Use `run.log`,
`alloc.csv`, `service.csv` and `bus.csv` for timing and allocation evidence.
For 11_I_Saw set replay/total seconds to 231/427, for 21_Inter use 291/555.
For a widgets-first run use `idle` in place of `d`, omit `OWNER_AFTER_WRITE`,
set `OWNER_ACTION_AT=60 OWNER_REPLAY_AT=123 OWNER_SECONDS=245 OWNER_REPLAY_MODE=d`
and omit `--fresh` since it is a single launch.

ToolShed verified the low launcher (376 bytes, CRC `5E4D6C`) and OPLPages
(2,510 bytes, `6F6307`). The descriptor and worker match the earlier build.
Omit `OWNER_LOW` to restore the paged control below. This experiment needs
one initially free system slot, the measured high-page layout, the matching
kernel and a free `$7E`. It does not change the standard player packages.

## Earlier paged control for error 207

In the [on-demand control](OPL-MEMORY-AND-TIMING.md#error-207), the driver
occupied system DAT slot 1. At 115.705 s Shell needed two consecutive pages
for a process descriptor. One was available above the slot. The allocator
rejected block 13, marker 3, and returned 207 despite 198 free physical
blocks. The directory process needed three more pages on a successful run.
Saving one driver page cannot cover this difference.

The opt-in `paged` experiment lets OS-9 reuse that whole address range.
It changes the running system temporarily. It requires no installation,
kernel patch, startup edit or change to OS9Boot.

1. The [waiting parent](../tools/opl-parent.inc) opens `/oplp` and asks
   the [SCF installer](../tools/opl-paged.inc) for 2,478 bytes through
   `F$SRqMem`. Ten consecutive system pages hold 2,080 bytes of
   position-independent code and 398 bytes of private state. The two
   [queue blocks](../tools/opl-block-ring.inc) remain separate.
2. At the final address, `OPL_Begin` registers the existing IRQ and VIRQ
   callbacks. It checks that both dispatch entries for user extension
   `$7E` are vacant and registers the service through `F$SSvc`. The parent
   closes the installer before forking the producer. IOMan releases the
   system mapping. In detached mode the foreground launcher exits, leaving
   the waiting parent and its worker.
3. Start at [PSG_QUEUE_OPEN](../tools/psg-irq-scheduler.inc). Only the
   installer's child can claim playback. The worker sends the same
   register values as the SCF driver through the [temporary service](../tools/opl-paged.def).
   Only the IRQ advances the playback clock. The existing parser, queue
   and chip transaction routines still do the work.
4. The parent waits for its child, including a killed child. After OS-9
   discards the task, the parent drops the child's mapping records without
   clearing those addresses in its own map. It stops sound, frees owned
   blocks, removes VIRQ and IRQ and restores both service entries to zero.
   The last step transfers control to the kernel's `F$SRtMem` handler so
   its return address lies outside the pages being freed.

For 11_I_Saw the installer received `$4200–$4BFF`. While both widgets were
open, slot 1 held ordinary RAM block `$36`. Shell PID 5 received `$3700`
at 117.136 s. PID 10 received `$3600`, `$3500` and `$3400`. Twenty unmarked
pages remained. Both widgets, the playback processes and `dir` overlapped.

### Paged control evidence

Patched Mega Mini MAME 0.289, HD6309 native, NTSC EOU 1.0.1, EmuDsk,
2 MB unless specified. The [observer](../mame/owner-probe.lua) verifies
the copied code against the listing and assembled bytes. Each widget run
below had a visible listing, intact startup and terminal mute, all source
writes in order, zero underruns and restored service and IRQ tables.

| Input | Source writes | Peak lateness from first write | p95 / peak from first melodic key |
| --- | ---: | ---: | ---: |
| Generated silent VGM | 32,400 | 31.9 ms | No key-on |
| 11_I_Saw | 49,252 | 206.6 ms | 35.3 / 103.9 ms |
| 21_Inter | 67,083 | 163.4 ms | 33.0 / 67.6 ms |

- **PASS** at 512 KB for the generated VGM with only two physical blocks
  free at the Calendar snapshot. No general 512 KB qualification.
- **PASS** for foreground parity (251 writes) then detached 11_I_Saw
  with both widgets. Pre-launch and post-parity maps matched.
- **PASS** for a planned repeat. The parent reaped the old worker,
  released its ring and song, then forked a new worker with both widgets
  still open. Both passes matched 32,400 writes. The service was removed
  after the second. M3U transitions remain untested.
- **PASS** for graceful interruption and forced worker death during dense
  playback. Each stopped after 3,581 ordered writes with complete mute.
  Memory maps, MMU, IRQ/VIRQ and both dispatch tables returned to their
  initial bytes. A new foreground launch after the kill delivered 49,252
  writes. WAV stereo output was active before the kill and silent in
  one-second windows at 69 and 72 s. Human listening remains open.
- **PASS** for a competing launch (250 Device Busy, original 251 writes
  intact) and injected VIRQ registration failure (237, no playback,
  restored maps and tables). OPL2 CCT and COMITEK.CCT matched 13 and
  7,267 writes. A separate 11_I_Saw run showed the counter moving from
  0004 to 0017 in 14 seconds. A strict one-update-per-second guarantee
  remains open.

### Reproduce the paged control on private copies

Use the [existing prerequisites](PLAYBACK-OWNER-PROBE.md#reproduce-on-disposable-media)
and fresh output directories. Use the launcher, never the internal worker
on its own. The worker assumes its parent installed the matching service.

```sh
python3 scripts/make-owner-fixtures.py build/stock-fixtures
track=build/stock-fixtures/opl.vgm
OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_SECONDS=165 \
  bash scripts/run-owner-probe.sh build/stock-control d o "$track"
OWNER_LAYOUT=paged OWNER_TIMING=assist OWNER_BUDGET=16 \
  OWNER_ACTION=widgets OWNER_AFTER_WRITE=5 OWNER_SECONDS=165 \
  bash scripts/run-owner-probe.sh build/stock-paged d o "$track"
python3 scripts/check-stock-opl.py "$track" build/stock-paged
```

The [checker](../scripts/check-stock-opl.py) must reject the control with
207. Inspect `calendar.png` and `directory.png` alongside `alloc.csv`,
`service.csv`, `bus.csv` and `run.log`. The [runner](../scripts/run-owner-probe.sh)
compares the complete boot floppy and startup contents. Guest metadata
writes are confined to disposable copies. The original helper and VHD
matched the canonical media before and after testing.

For the dense VGMs use 235 or 290 seconds. For the parity warmup add
`OWNER_WARMUP=1`, allow 30 more seconds and pass `--after 76` to the checker.
For the generated repeat use `OWNER_REPEAT=1 OWNER_SECONDS=266` and split
the bus capture between workers at 145.75 s for separate single-track checks.
To reproduce the failed fresh launch instead, omit repeat and set
`OWNER_REPLAY_AT=159 OWNER_SECONDS=265`. For interruption omit widget
actions, use `OWNER_HOLD_TICKS=961` with mode `s` or `k` and 92 seconds.
Mode `k` targets only the launcher's own test child.

ToolShed verified the ordinary paged test modules. The launcher is 334
bytes (CRC `8EF92E`), OPLPages 2,220 (`9113BC`), oplp 38 (`A1AC29`) and
cctopl 6,688 (`7E2AE4`). The repeat variant has a different launcher.

## Boundaries and rollback

- **237 in the original paged control.** With both widgets left running after final teardown,
  all system DAT slots were occupied. A fresh invocation returned RAM Full
  before reaching the page request. The next directory listing still worked.
  A planned second worker avoids relinking. It does not fix cold attachment.
- This depends on ten consecutive pages at setup, a free system slot,
  an unused service number and the tested HD6309 kernel ABI. It trades
  three original driver/path pages for ten pages and a waiting parent.
  Killing both owner processes, failure during teardown, physical NMI
  safety, other EOU builds, mixed playlists and PAL/6809 are unverified.
  If rollback cannot unregister a callback, the installer retains its
  storage to avoid a dangling IRQ. Reboot the disposable test instance.
- Keep the experiment on the research branch. Omit `OWNER_LAYOUT=paged`
  and use the regular build scripts to roll back. The original executable
  and three standard IRQ packages rebuilt byte-identically. All four
  package tests passed. Before hardware use, review lifetime and teardown
  and repeat the [CoCoSDC checks](LESSONS-LEARNED.md#physical-coco-verification-still-open).
  The original physical failure occurred at widget launch.

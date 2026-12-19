# Restored Mega Mini OPL timing and compact display

## OPLAB driver comparison

**PASS by physical listening for Sides, Prime, Solo and Pairs with the paced driver.**
After the cable was fixed, the operator reported that ownerprobe worked.
With the original pcheck setup only the later high notes of Sides played
and Solo was silent. With the restored timing both Sides and Prime played
in full. The operator also confirmed Solo and Pairs. No result was reported for Prime with the original driver.

Sides plays six low notes on bank 0 followed by six high notes on bank 1.
Each group cycles through left, right and both outputs. Solo uses bank 0
for both pitches. Prime adds 57 QUIET26 setup writes and a 100 ms wait
to Sides. Sides succeeding without that preamble let us keep the
[write change](../tools/cct-eou-opl-spacing.patch) without adding setup writes.

Both disk directories contained identical pcheck binaries (CRC 057E70).
The root driver matched the panel-v2 driver (CC7CF8). The slow
directory contained driver 822724. Both bundles use descriptor DC1855.
The change shares an indexed port path between banks, lengthens the
address-to-data delay and holds the slot longer after the data write.
The experiment cannot isolate a single instruction or a minimum delay.

MAME produced sound on both builds. The measured minimum address-to-data
interval was 7.82 us versus 11.17 us in the [local traces](../build/OPLAB/evidence.txt).
These are emulator measurements. Register order and a moving clock alone
did not demonstrate audible physical playback.

## Rebuild the driver from the research root

```sh
out=$(sh scripts/build-eou-checkpoint.sh panel)
shasum -a 256 "$out/build/cctplay" "$out/build/cctsound"
```

The [checkpoint table](EOU-CHECKPOINT.md) lists both hashes. The driver
bundle is byte-identical to the physical OPLAB slow copy. It fills five
system pages exactly (1,184 resident code bytes and 96 data bytes).
Use panel-v2 to reproduce the earlier pair. Install both files together
on a fresh boot. No preloads or boot changes are needed.

## From pcheck to cctplay

The [player changes](../tools/cct-eou-display.patch) add 152 code bytes
and one data byte. In CCT_OPEN_SOUND a three-tick yield gives Shell time
to enter its wait queue before Install checks foreground ownership.
This addresses the intermittent plain-text launch seen during testing.
It cannot guarantee Shell has reached the queue. Background playback
still requires no input and sends no cursor controls.

CCT_Draw hides the cursor on first paint. CCT_Refresh overwrites just
the progress row or the clock and bar on the left in Browse. A one-row
player rewrites its single line in place. Layout changes still redraw
the panel. CCT_PanelEnd requests a visible cursor on exit, assuming
the usual Shell setting. It cannot recover a previously hidden setting.

## Integrated MAME results

**PASS** on patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, with
GShell, Calculator and Calendar open. The disposable boot helper,
startup and OS9Boot matched their originals. See the [saved checks](eou-steady-checks.txt).

- Two six-minute trials each delivered 131,860 ordered writes. Three
  Browse trips during 3,200 disk reads left at least 19 blocks ready
  at refill publication. Of 15 keys the slowest took 0.987 s to reach
  the handler and 1.953 s to finish painting. Initial fill took 82.2 s
  under this load. The startup retries still matter.
- Twelve minutes with 6,400 reads delivered 263,720 ordered writes
  through 141 refills. The peak callback rose from 2.659 to 2.868 ms.
  An 86-write burst still used four callbacks at 22 records per pass.
  The separate 21-write ending with mute took 3.329 ms. Writes ranged
  from 50.882 ms early to 51.559 ms late in the long run.
- Nine background completions, track changes, invalid selection,
  stop, replay, finish-current and 32×1, 32×6 and 40×4 Browse passed.
  The dense fixture contains no positive note gates. Ordered writes
  alone cannot certify sound quality.
- The [test disk](../build/steady/STEADY26.DSK) ran directly from /h1.
  The [player](../build/steady/demo/player.png) and loaded
  [Browse](../build/steady/cycles/child2.png) showed the expected fields.
  The disk trial sent 115 time updates without a line erase, five
  cursor hide/restore pairs and returned to [Shell](../build/steady/demo/done.png).
  BREAK also restored the cursor before background replay. Sampled OPL
  output was nonzero. Dense and song were deliberately stopped in this trial.

Recheck local captures from the repository root. The lab uses
[the navigation schedule](../mame/eou-navigation.lua) and logs I$Write
buffers at DrawWrite and CursorRestore. Generated captures are local.

```sh
cd build/steady
bash checks.sh
python3 ../../scripts/check-eou-navigation.py cycles
python3 proof.py
```

## STEADY26 on the physical CoCo

**PASS for general playback by operator report.** The operator also
observed that Q then F displayed “Finishing track...” without an
immediate Shell prompt. The foreground player still owns playback.
This is a usability limitation. The report did not establish whether
the prompt returned at the end of that track.

In the [MAME finish capture](../build/steady/ui-finish/run.log), F was
scheduled at 137 s. The player was still present at 144 s, completed
at 163.49 s and was gone at 168 s. Only one playlist entry played.
See [the controls](EOU-COMPACT-PLAYER.md) for the ownership rules.

**Still to verify individually on hardware** are cursor restoration,
flicker during updates, return to Shell after the final note, skipping
the next playlist entry, cancellation, restart and loaded Browse.

### Repeat the physical checks

Cold boot
stock EOU, mount STEADY26.DSK as /h1, keep both widgets open and run
these commands one at a time in a foreground Shell.

```text
chx /h1
cctplay /h1/demo.m3u
cctplay /h1/Music/Dense.vgm
cctplay /h1/song
```

First listen for both pitches and watch for steady text with no cursor.
Check that the cursor returns at Shell. Then try B, enter Demos, go up
and return with B while listening. Try Q then S and restart. Q then F
during Solo should finish Solo only. Once these work, try a directory
listing in another Shell. The disk omits the long stress utility that
previously tied up the physical machine. CoCoSDC load timing remains open.

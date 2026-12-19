# Compact cctplay and Browse

For the current player with previous and next keys, persistent Browse and
a steady display between tracks, see [SKIP26](EOU-SKIP.md).
The instructions below describe the earlier STEADY26 panel.

This research build adds the text player to cctplay. The [handoff
checkpoint](EOU-CHECKPOINT.md) stays the default. From the repository root run

```sh
out=$(sh scripts/build-eou-checkpoint.sh panel)
echo "$out"
os9 ident "$out/build/cctplay" "$out/build/cctsound"
```

Open MULTITASKING.md and cct_os9.asm **in that printed directory**.
The root assembly is an earlier experiment. The [panel patch](../tools/cct-eou-panel.patch)
applies after handoff. The [navigation change](EOU-NAVIGATION.md)
then adds key checks during long refills. The builder adds the [window query](../tools/cct-window.inc),
[display and keys](../tools/cctpanel.inc) and [browser](../tools/cctbrowse.inc).
Finally it applies the [OPL delays](../tools/cct-eou-opl-spacing.patch)
and [foreground and display changes](../tools/cct-eou-display.patch).
See the [hardware and MAME results](EOU-OPL-SPACING.md).

Install **both** binaries in the execution directory. The private install
request changed to $8F because the status contract changed. Start fresh
with no older modules resident. For a temporary test, copy both in binary
mode to /h1, give both execute permission and use a fresh Shell.

```text
chx /h1
cctplay /h1/song
```

Use panel-v2 for the previous navigation build or panel-v1 for the first panel. For rollback without the
interface build handoff and use both of its files. Neither build
requires an OS9Boot or startup change.

## Controls

- B opens Browse at the playing folder. Up and Down move the cursor.
  Right or Enter opens a folder. Left or Enter on [..] goes up and
  highlights the folder just left. B returns to the song.
- Enter on a playable VGM or CCT replaces the current track and ends
  playlist mode. The player checks the header first. Unsupported chip
  or decoder errors can still occur after the switch. Open M3U from
  the command line. Auto Play and Next reflect the existing playlist.
- Q opens the quit prompt. Esc may send BREAK on hardware.
  Use B to return to the player.
- Q then S stops the music, releases resources and returns to Shell.
- Q then F closes the display and prints “Finishing track...”.
  **Shell waits until the current track ends.** The same foreground
  process still refills the queue and cleans up. Already queued repeats
  still play. The player skips the next playlist entry.
- For an immediately available prompt, launch with `&` from the start.
  Background playback leaves the keyboard alone and has no panel.
  The [finish build](EOU-FINISH.md) adds independent foreground playback.
- The bar tracks score time at approximately 60 ticks per second.
  Unknown duration shows elapsed time. Narrow or short windows shorten
  fields or show one row. In one row, Browse shows the selection alone.

## How the music keeps playing

Install checks once whether the player's parent is waiting and this
process is its newest child. CCT_Interactive also checks input and
output devices. This is a Shell+ launch heuristic, not a general OS-9
foreground guarantee. Other shells and launchers need testing.

CCT_MID_BLOCK checks for pending input or directory work during long
refills. The producer keeps its private mapping. CCT_PUBLISH passes a complete block to the clock and releases its mapping
before CCT_Panel runs. Status X holds count and state, Y the score tick.
When fewer than 12 of 24 blocks remain after publication the decoder
continues immediately. CCT_PAUSE also serves the panel when the queue
is full or the last block is draining. The count is a snapshot, not a lock.
The IRQ still does no file, keyboard or display work.

CCT_Scan reads one directory record per pass and queries its attributes.
The browser has its own path and never changes the working directory.
CCT_CloseDir releases it on navigation, quit, selection and song end.
The cache holds 96 entries including the parent. Paths are limited to
128 bytes. A track boundary closes Browse. Only CCT_Select requests
a switch. CCT_Switch reuses VGM_OPEN_FILE after mute and deallocation.

| Module | Bytes | CRC | Data |
| --- | ---: | --- | ---: |
| cctplay | 11,377 | 832DBE | 6,491 |
| CCTSound | 1,800 | CC7CF8 | 35 |
| cctq | 38 | DC1855 | — |

ToolShed reported good CRCs. The copied gate uses 250 bytes of one
page. Playback uses 1,182 bytes of code plus 96 bytes of data in the
same five pages. The queue, IRQ budget and dense OPL rules are unchanged.

## MAME observations for panel-v1

See [panel-v2 results](EOU-NAVIGATION.md) for the faster panel build.

Patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, stock EOU, GShell,
Calculator and Calendar. Disposable images only. The runner compared
the boot disk, startup, OS9Boot and staged binaries byte for byte.
[Saved check results](eou-panel-checks.txt) cover the first panel pair.
Links into build are local evidence. The emulator ran without audio
output. These are register traces and screen observations.

- **PASS** [Player](../build/mini/ui-browse/back.png),
  [child](../build/mini/ui-browse/child.png) and
  [parent](../build/mini/ui-browse/parent.png). The first 520 OPL2 writes
  and all 13 on the second song matched. First track spanned 40.886 s
  to mute for 40.884 s of source waits. Also checked CoWin working areas
  [40×4](../build/mini/w40-4/back.png), [32×6](../build/mini/w32-6/child.png)
  and [32×1](../build/mini/w32-1/back.png).
- **PASS** [Enter on Moon](../build/mini/ui-switch/choice.png) switched after
  246 writes. [Reject a utility](../build/mini/invalid/reject.png) left the
  whole playlist intact. [Finish](../build/mini/ui-finish/after.png) played
  only the first track. [Stop and restart](../build/mini/ui-panel/after.png)
  left the background launch without a panel. [Redirected output](../build/mini/redirect/after.png)
  retained ordinary text.
- **PASS** [Disk-first Browse](../build/mini/busy/run.log) entered
  [Demos](../build/mini/busy/child.png), returned to
  [Music](../build/mini/busy/parent.png) and closed. All 131,860 OPL3
  writes matched during the six-minute song, with 2,202 of 3,200 reads
  overlapping playback. At least 22 blocks were ready at each refill
  publication. One initial 207 recovered on retry. Fill took 84.613 s.
  Waiting only at a full queue delayed a key about 16 s in the first
  trial. After adding the publication check, the five scheduled keys
  took 0.6–4.2 s to reach the input handler. Schedules differed.
- **PASS** Separate [12-minute background run](../build/mini/double22/run.log)
  completed 141 refills with all 263,720 writes, 6,166 overlapping reads
  and no starvation. Peak lateness on this fixture was 51.377 ms.
  It does not measure the earlier 107 ms melodic attack case.
  [Shell+ W](../build/mini/collect/run.log) collected each finished job.
  Nine completions and all 3,200 reads succeeded. Uncollected jobs
  still have the [known 237 limitation](EOU-SHELL-237.md).

Recheck the retained observer captures from build/mini. The
[panel checker](../scripts/check-eou-panel.py) expects the short fixture
named single beside the capture directories. Review screens separately.
Use the launch checker for disk-first runs. The sustained refill check
requires 90% read overlap and applies to double22 here.

```sh
cd build/mini
s=../../scripts
python3 $s/check-eou-panel.py browse ui-browse w32-6 w40-4 w32-1
python3 $s/check-eou-panel.py switch ui-switch
python3 $s/check-eou-panel.py finish ui-finish
python3 $s/check-eou-panel.py stop ui-panel
python3 $s/check-eou-panel.py reject invalid
python3 $s/check-eou-shell.py waited collect
python3 $s/check-eou-launch.py busy dense
python3 $s/check-eou-gates.py busy dense
python3 $s/check-eou-refills.py --minutes 12 --budget 22 double22
```

## Still to verify

**Physical follow-up.** See [STEADY26 results](EOU-OPL-SPACING.md)
for the current panel. Start with GShell and both widgets.
Listen for a missing beat, a stretched note or a click when opening
folders during CoCoSDC activity. Check that B restores the same song,
S silences it, F skips the next track, and a second launch works.
Also pending on this build are real CCT, PSG and GMC tracks, 6809,
512 KiB, large directories, live resizing, alternate launchers and
native low-resolution GShell. A smaller CoWin rectangle tests layout
only. No upstream PR or boot modification is part of this work.

# STAY26 · Keep Browse open

The FINISH26 operator reported that Esc at the quit prompt stopped the
music. CoCo BREAK can send an OS-9 abort before the panel reads a key.
**B** now cancels the question. BREAK remains available for cancellation.

| During playback | Result |
| --- | --- |
| B | Toggle Browse |
| Q then B | Return to the previous view, including the folder and selection |
| Q then S | Stop and return to Shell |
| Q then F | Return to Shell while this track finishes |
| Enter on a file | Play it in place and keep Browse open |

When Browse is open, an M3U continues through its entries. Selecting
a file replaces the playlist as before. After the last song the chip
is silent, the song blocks are released and **Stopped** appears in the
split view. Enter plays the selection, B toggles the view and Q exits
directly. A one-line browser uses its entire row for the selection.
If Browse is closed when playback finishes, the normal Shell return
is unchanged.

## Physical check

**NOT RUN on hardware with this build.** Cold boot stock EOU with
[STAY26.DSK](../build/stay/STAY26.DSK) as /h1. Keep GShell, Calculator
and Calendar open. Start in a foreground Shell.

```text
chx /h1
cctplay /h1/demo.m3u
```

1. During Solo, press B. Move up and down. Watch the names and song
   title for flashing. Open Demos and press Enter on Pairs.
2. Check that the list stays in place during loading and after the last
   note. Press Enter to replay Pairs. Try Q then B while it plays.
3. After it stops, choose another file or press Q for Shell. Try
   `cctplay /h1/Music/Dense.vgm`. Check Q then S, restart, and Q then F
   with a directory listing in the same Shell.

## Build and trace

```sh
out=$(sh scripts/build-eou-checkpoint.sh stay)
echo "$out"
os9 ident "$out/build/cctplay" "$out/build/cctsound"
```

Read MULTITASKING.md in that directory. The [assembly changes](../tools/cct-eou-stay.patch)
add 389 player bytes and four process data bytes to FINISH26. The
driver bundle is identical. Use stage `finish` for rollback.

- CCT_MoveMark uses relative CoWin movement to replace two characters.
  At a list edge only the file rows on the right scroll. A single row
  overwrites the selection. Full Browse frames pad names in place to
  remove stale characters without erasing the line first.
- CCT_PanelStart resets song counters separately from the directory.
  CCT_Switch reuses the session. The old view remains visible during
  loading. File loading can still take time and transitions have an
  audible gap.
- CCT_IdleBrowse sleeps between keyboard checks after completion. The
  open player keeps the service and reusable queue, up to 24 blocks
  of 8 KiB, as it does between playlist entries. Q releases them.
  A second player cannot take the device during this session.

## Evidence

**PASS in patched Mega Mini MAME, HD6309, 2 MiB, NTSC, stock EOU with
both widgets open.** The [saved checks](eou-stay-checks.txt) include
four marker-only moves in the selection trial, a separate
scroll test, playlist advance, stop, restart, background replay, Q F
and the 12-minute dense run. The exact disk played Pairs twice with
1,080 ordered writes each and kept the [same selection](../build/stay/demo/idle.png).
The [return from Q](../build/stay/demo/resume.png) restored Browse.
The boot helper, startup and OS9Boot compared equal. No physical
flicker measurement is implied by the frame traces.

Under 3,200 reads, the 15-key schedule passed. Median time to paint
was 1.004 s, peak 2.864 s, compared with 0.752 and 1.865 s on FINISH26.
These include folder operations. Less redraw does not guarantee less
disk latency. An alternate erase-to-end variant missed the first key's
timing check and was excluded.

The [selection](../mame/eou-stay.lua) and [scroll](../mame/eou-stay-scroll.lua)
schedules use the FINISH26 short playlist observer. Recheck local captures
from the repository root with the following commands.

```sh
cd build/stay
python3 ../../scripts/check-eou-stay.py stay scroll
python3 ../../scripts/check-eou-finish.py life2 load2
python3 ../../scripts/check-eou-navigation.py cycles
bash confirm.sh
python3 diskcheck.py
```

Generated images, captures and lab scripts stay local.

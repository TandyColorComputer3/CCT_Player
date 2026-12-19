# EDGE26 · Folder playback and a full progress bar

**Research build.** [EDGE26.DSK](../build/flow/EDGE26.DSK) is a local
360 KiB test disk. Cold boot stock EOU with the disk mounted as /h1.
Leave GShell, Calculator and Calendar open. In a foreground Shell run

```text
chx /h1
cctplay /h1/demo.m3u
```

1. Watch [Solo](../build/flow/wall/full.png) reach the right edge at
   00:23/00:24. The playlist advances to Pairs. Press B and watch
   [Pairs](../build/flow/wall/fullbrowse.png) fill at 00:08/00:09.
   At Stopped, Q exits.
2. Run the same command again. Press B during Solo. Move down twice to
   Solo.vgm and press Enter. Next should now show Dense.vgm. Move up
   to Demos and press Right. Leave the cursor there. Dense should start
   after Solo while Demos stays visible. Left still goes up. A six-row
   browser shows [five names](../build/flow/roll/scrolled.png).
3. Check Q then B returns to Browse. Try Q then S and restart. During
   Solo with Dense next, try Q then F. Run dir /h1 while Solo finishes.
   Dense should stay silent. Avoid Esc because the OS may send BREAK.

**Physical CoCo NOT RUN.** Check both channels, note releases, visual
flicker, final-second visibility and real CoCoSDC delays before adding load.

## How to follow the change

```sh
out=$(sh scripts/build-eou-checkpoint.sh edge)
echo "$out"
os9 ident "$out/build/cctplay" "$out/build/cctsound"
```

Read MULTITASKING.md in that directory. The [change](../tools/cct-eou-edge.patch)
adds 80 bytes to STAY26 cctplay. Process data stays at 6,497 bytes and
cctsound is byte-identical. Rebuild with `stay` to roll back.

- CCT_Bar fills every visible cell during the final displayed second.
  CCT_CompleteBar makes a last write if natural completion came early.
  There is no added pause, so that fallback can be brief. Unknown
  durations have no countdown. A one-second song starts full.
- A command-line file plays on its own. An M3U follows its entries.
  Enter on a Browse song replaces either with that folder's remaining
  songs in directory order. There is no A switch or Auto label.
  Next names a successor when one exists and space permits.
- CCT_FolderNext opens a separate directory before the new clock starts.
  It finds the playing name, probes later entries, saves one path in
  the retired playlist buffer and closes the directory. Cursor movement,
  changing folders and closing Browse cannot redirect playback. At EOF
  an open browser waits for Enter or Q. A closed player returns to Shell.
- Looking ahead can add loading time in large directories. The visible
  cache holds 96 entries. The independent scan can continue beyond it.
  CCT_Probe checks a 36-byte header, not full song integrity. The loader
  can still reject malformed data, unsupported chips or removed media.
  No recursive descent, playlist expansion inside folders or wrapping.

## MAME evidence

[Checks](eou-edge-checks.txt) used the 2 MiB 6309 Mega Mini research
emulator with both widgets. The boot helper, startup, OS9Boot and mounted
test disk compared equal after the direct disk runs. Register traces
establish order, not physical sound quality.

The [wall](../mame/eou-edge-wall.lua) and [folder](../mame/eou-edge-folder.lua)
schedules use EDGE26 directly. For [mixed](../mame/eou-edge-mixed.lua)
and [finish](../mame/eou-edge-final.lua), append readme as notes,
a More subdirectory and Solo.vgm as Last.vgm in Music/Demos on a copy.
[Early EOF](../mame/eou-edge-early.lua) uses a one-second fixture as
single and a copy as long with header offset $18 set to 529,200 samples.
Both played the same 13 writes. The screenshots and logs remain local.

The original 3,200-read navigation schedule **failed** its start-time
condition. Playback started at 254.103 s, just after the first scheduled
key. All 131,860 writes matched. Repeating with only the first cycle
offset changed from 254 to 259 in eou-navigation.lua passed all 15 keys.
Median time to paint was 1.205 s and peak was 3.000 s. The 12-minute
6,400-read run matched all 263,720 writes. Peak timing error was 51.561 ms.

Recheck the local captures from the repository root with

```sh
python3 scripts/check-eou-edge.py build/flow
cd build/flow
python3 ../../scripts/check-eou-stay.py stay roll
python3 ../../scripts/check-eou-finish.py life2 load2
python3 ../../scripts/check-eou-navigation.py cycles   # known start-time failure
python3 ../../scripts/check-eou-navigation.py --first 259 later
bash confirm.sh
python3 diskcheck.py
```

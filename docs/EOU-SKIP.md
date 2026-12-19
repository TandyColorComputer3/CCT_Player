# SKIP26 · Previous and next song

While the main player is playing, **Left** starts the previous track and
**Right** starts the next. Neither direction wraps. A missing neighbour,
a standalone file or an idle player leaves the current state unchanged.
In Browse the arrows still navigate folders. At Q, B still goes back.

## Try it on the CoCo

**Physical test NOT RUN.** Mount the local `build/skip/SKIP26.DSK` as
/h1 and cold boot stock EOU. Leave GShell, Calculator and Calendar open.
Start in a foreground Shell without disk stress.

```text
chx /h1
cctplay /h1/demo.m3u
```

1. During Solo try Left. The clock should keep advancing. Press Right
   to play Pairs, then Left within nine seconds to return to Solo.
2. Press B, Down twice, Enter on Solo.vgm, then B to close Browse.
   Next now says Dense.vgm. Right should load Dense while Solo stays
   visible. Left should return to Solo. Listen for stuck notes.
3. Try Q then S and restart. After a skip, Q then F should return to
   Shell and finish only that song.

## Follow the change

```sh
out=$(sh scripts/build-eou-checkpoint.sh skip)
os9 ident "$out/build/cctplay" "$out/build/cctsound"
```

Read MULTITASKING.md in the printed directory. The [patch](../tools/cct-eou-skip.patch)
adds 253 bytes to HOLD26. Data remains 6,497 bytes. Rebuild with hold
to roll back. The driver, descriptor and boot are unchanged.

CCT_Previous scans backward within Todd's packed playlist. For a song
chosen in Browse, CCT_FindPrevious saves the private directory position,
seeks back in 32-byte RBF records and restores the forward scan. It
stores the preceding path in unused playlist space. CCT_NextSong uses
the existing next path. The key handler requests a normal song switch.
Only after stopping and releasing mappings does CCT_Switch reload.
Disk lookup can add loading time. A missing M3U target or a file removed
after the scan can still produce a normal loader error.

## MAME evidence

[Capture results](eou-skip-checks.txt) cover the [test disk](../mame/eou-skip.lua)
and [three-entry playlist](../mame/eou-skip-middle.lua) on 6309, 2 MiB,
GShell and both widgets. The latter uses a copy with notes, a subfolder
and Last.vgm (Solo) appended after Pairs in Demos. The playlist has Solo,
Pairs and Last with a comment and blank line after Solo. Both directions
skipped the non-song entries. Checks compare actual keys, starts, OPL
writes, title frames, cursor behavior during switches and resource maps.

The separate 12-minute stress test preserved all 263,720 writes. The
15-key Browse stress run peaked at 2.517 seconds to paint. These stress
runs do not measure the new skip keys under load.

```sh
cd build/skip
python3 ../../scripts/check-eou-skip.py .
python3 ../../scripts/check-eou-hold.py .
python3 ../../scripts/check-eou-edge.py .
python3 ../../scripts/check-eou-stay.py stay roll
python3 ../../scripts/check-eou-finish.py life2 load2
python3 ../../scripts/check-eou-navigation.py cycles
bash confirm.sh
python3 diskcheck.py
```

These checks require retained local captures. Images and media stay outside Git.

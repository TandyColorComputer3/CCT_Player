# HOLD26 · Keep the main player visible between songs

The previous player erased the display and restored the cursor at EOF
even when another song was queued. In the [assembly change](../tools/cct-eou-hold.patch),
CCT_CheckView keeps the window anchor on a clean transition with uiNext.
Song blocks are still released immediately. CoWin retains the text during
loading. CCT_Panel waits for Running, then CCT_Draw writes one replacement
frame. CCT_Line and ListFill pad shorter rows. When Next occupied a separate
fourth row, only that obsolete row is erased after the new content.
CCT_LoadFailed restores the console before an error message.

## Physical CoCo check · NOT RUN

Cold boot stock EOU with [HOLD26.DSK](../build/hold/HOLD26.DSK) on /h1.
Keep GShell, Calculator and Calendar open. Run in a foreground Shell.

```text
chx /h1
cctplay /h1/demo.m3u
```

1. Leave Browse closed. Watch [Solo during the transition](../build/hold/handoff/handoff.png)
   change to [Pairs](../build/hold/handoff/playing.png). Check for a blank
   panel, cursor flash or leftover Next text. After Pairs the prompt returns.
2. Run the same command again. Press B, Down twice, Enter on Solo.vgm,
   then B to close Browse. The new successor is Dense. Watch the completed
   [Solo panel](../build/hold/switchmain/loading.png) stay visible through
   the longer load and [change to Dense](../build/hold/switchmain/changed.png).
   Q then S stops. Repeat with Q then F during Solo to finish only Solo.

The change keeps text visible during an audible loading gap. CoWin does
not promise an atomic screen swap. Physical flicker requires observation.

## Evidence and rollback

[Recorded checks](eou-hold-checks.txt) on the 2 MiB 6309 Mega Mini MAME
configuration show no intermediate frame between completion and the
replacement. The first new frame was observed 29.0 ms after Start for
[Pairs](../mame/eou-hold-handoff.lua) and 14.7 ms for
[Dense](../mame/eou-hold-hold.lua). These are frame trace times.
[Small windows](../mame/eou-hold-small.lua) used the one-second fixture
for both Neon and Star. The [failed load](../mame/eou-hold-failure.lua)
used a copy with bad.m3u listing Pairs then /h1/absent.vgm.
The [error and cursor](../build/hold/missing/after.png) remained visible.
Stock boot helper, startup and OS9Boot comparisons passed.

Build from the research root. Use edge instead of hold to reproduce
the preceding player. The new module adds 45 bytes, keeps 6,497 bytes
of process data and uses the same sound module as EDGE26.

```sh
out=$(sh scripts/build-eou-checkpoint.sh hold)
os9 ident "$out/build/cctplay" "$out/build/cctsound"
python3 scripts/check-eou-hold.py build/hold
python3 scripts/check-eou-edge.py build/hold
cd build/hold
python3 ../../scripts/check-eou-stay.py stay roll
python3 ../../scripts/check-eou-navigation.py cycles
python3 ../../scripts/check-eou-finish.py life2 load2
bash confirm.sh
python3 diskcheck.py
```

Capture checks require the local lab outputs. Disk images and recordings stay local.

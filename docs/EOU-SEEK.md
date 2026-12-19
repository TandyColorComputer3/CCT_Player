# SEEK26 · Track position, Browse and cartridge checks

Build with `sh scripts/build-eou-checkpoint.sh seek`. Use both cctplay
and cctsound from the printed directory's build folder. The service now
returns a clock sample in A. Roll back with `sh scripts/build-eou-checkpoint.sh skip`
and replace both files on a cold boot. Neither build edits the EOU boot.
The [measurements](eou-seek-checks.txt) identify the tested files.

## Try the controls

* In the main player tap Left or Right for the previous or next track.
  Hold for about 0.3 seconds to start moving in five-second steps.
  Music continues during the preview. Release to seek within the song.
* In Browse, Up and Down move one row. Left and Right move to the
  first and last visible names. Press again at that edge to move five
  entries. Enter opens a folder or plays a song. Select [..] and press
  Enter to go up. B closes Browse. Q then B cancels the quit question.
* Q then S stops. Q then F returns control to Shell while the current
  song finishes. Do the first listening test in a foreground Shell.

## Follow the change

The [checkpoint patch](../tools/cct-eou-seek.patch) updates the generated
MULTITASKING.md with links to the assembled source. The new
[seek routines](../tools/cctseek.inc) run in the player.

**Key timing.** CCT_Panel uses SS.KySns to check the arrow after SCF
reports a key. Counting score ticks made some quick taps seek during
rests. ReadStatus returns the NTSC D.Tick down counter in saved A.
The threshold is 18 ticks, subject to panel scheduling. A missed poll
of a second or more can lose a wrap. VTIO support matters. The service
still occupies five pages for playback and one for the gate. The driver
file size is unchanged. The player grew by 718 bytes and its data by 14
bytes over SKIP26, still 26 data pages.

**Repositioning.** After cancellation and unmapping, CCT_SeekBegin
retains the file's RAM blocks. The normal decoder replays commands
silently into the closed browser's storage. CCT_SeekWait counts
60 score ticks per displayed second, carrying the fractional wait.
CCT_RestoreImage queues settings before the remaining music. OPL3 mode
comes first and key-on registers last. GMC restores its selected latch.
Seeking costs a decode from the beginning and a queue refill. Expect a
pause, especially in dense songs. An oscillator or envelope can restart.
An unknown-length track can end before the requested position.

**Progress.** VGM normally provides its sample count and loop length.
The CCT loader has no equivalent total. When a finite song has no
displayable duration, CCT_Duration uses the waits already decoded at
CCT_FINISH. It includes tick wraps, a previous seek offset and a final
fractional second. No additional file pass. Until then the panel shows
elapsed time. Endless playback stays elapsed-only. Tiny views can omit
the bar. M3U selects songs, each with its own clock. The player recognizes
#EXTM3U. The M4U spelling in the original README describes playlists.

**Browse.** CCT_Scan reads up to seven directory records on entry,
then caches a spare name on demand. It retains the path until EOF,
a directory change, closing Browse or cleanup. CCT_PageRight can read
five more records. An unusually sparse directory may take more presses.
The 96-entry cache limit remains. The 674-track VHD has smaller lists
and the original folders for access beyond the first page of names.
With the same folder and no stress, B input to the completed five-name
frame went from 2.068 s to 0.193 s. The previous build processed 96
entries before movement. This one cached six. Under 3,200 disk reads,
15 updates in a separate small-folder test took a median 1.217 s and
a peak 2.356 s from scheduled key to frame. The previous SKIP26 peak
was 1.981 s. The larger-folder result does not establish a speedup
under sustained contention.

## Cartridge results

* **PASS in MAME** on a standard Multi-Pak with only CoCoPSG in slot 2.
  VGM and both OPL CCT types displayed Todd's missing-chip message
  and returned to Shell without starting the queue. A subsequent PSG CCT
  started with a 27-second bar. CCT_LOADER_CHECK_FOR_MMMPI reuses the
  VGM detection result. CCT_Probe also rejects these CCT entries before
  a Browse switch. The [Browse rejection test](../mame/eou-seek-reject.lua)
  selected ACID.CCT and A-BBSTRO.CCT during BEAST1.CCT. Both attempts
  showed Cannot open. All 3,746 PSG writes matched uninterrupted playback.
* **GMC detection unresolved.** The MAME GMC device implements the
  SN76489 write path. Reading FF41 before normal MPI restore gave zero
  in all 984 samples with the cart and all 984 without it.
* **CoCoPSG readback promising in MAME only.** FF5F matched all 1,893
  sampled data values with the cart. An empty slot matched the 99 zeros
  and missed all 1,794 nonzero values. This checks a selected register,
  not a unique device ID. Other hardware and real open-bus values can
  differ. The observer read only in disposable MAME runs. No new probe
  writes or mandatory detection gate were added. Keep the existing
  -gmc and -psg slot options. See the [standard MPI tests](EOU-SKIP-MULTIPAK.md).

## Repeat and inspect

The local lab uses disposable copies of stock EOU on coco3h with 2 MiB,
GShell, Calculator and Calendar. Standard MPI runs use Ample 0.289 with
slot 4 FDC, GMC slot 1 and/or CoCoPSG slot 2. OPL tests use the separate
Mega Mini MAME research build. For the local captures run
`python3 scripts/check-eou-seek.py build/seek26`. The schedules use
the lab observer's on callback and local media. No music is in Git.

* [Main arrows](../mame/eou-seek.lua) holds each direction for 1.35 s
  in the VGM run. The OPL2 CCT run starts holds at 134 and 143 seconds.
  GMC, PSG, AY and OPL3 CCT use 0.78 s holds. Compare selected-slot
  writes with a run of the same track without keys. Match the restored
  register image and ordered continuation near the selected time.
  These are register comparisons, not audio phase or listening tests.
* [Browse](../mame/eou-seek-pages.lua) selects parent, 004, 009, 005,
  parent and 004 in ALL. The speed run uses Down for all five moves.
* [Mixed playlist](../mame/eou-seek-duration.lua) uses a disposable
  bars.m3u with Pairs, A-BBSTRO.CCT, Pairs, Pairs with header bytes
  24–27 cleared, then a 90-second loop fixture repeated once. All five
  bars filled. ACID.CCT separately went from elapsed to 01:05/03:38
  and filled at 03:37. Earlier regression schedules and expected key
  bytes were adapted locally to Enter for folder traversal. The loaded
  navigation schedule starts at 259 s because the first run's 254 s
  key preceded playback. All 263,720 writes remained ordered in the
  twelve-minute stress run. Startup under load can still take over 90 s.

## Physical CoCo · NOT RUN

Cold boot stock EOU with one test image mounted as /h1. Leave GShell
and both widgets open. In Shell use `chx /h1`, then
`cctplay /h1/demo.m3u` on SEEK26.DSK or `cctplay /h1/start.m3u` on
the collection VHD with OPL. Use `cctplay /h1/lists/psg01.m3u` or
`cctplay /h1/lists/gmc01.m3u` for those cartridges.

1. Check taps, sustained holds and release on a familiar song. Listen
   for lost voices, pitch changes, a stuck note or a delayed restart.
2. Check both visible edges, five-entry steps, Enter on [..] and folder
   selection. Verify the music continues while browsing.
3. Check the final bar cell, the next song's reset, Q S and relaunch,
   then Q F and a Shell command. Repeat with bounded disk activity.
4. Check absent OPL and restart with a supported song. Cartridge
   identification, real CoCoSDC delays, narrow-window behavior on
   hardware and seeking under heavy contention remain unqualified.

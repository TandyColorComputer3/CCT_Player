# Launching cctplay while the disk is busy

**PASS for the disk-first Error 207 reproduction in MAME.** The
[research patch](../tools/cct-eou-launch.patch) changes startup and
ownership. The 1,181 bytes of resident playback code are identical to
the [limited-wait build](EOU-CONSECUTIVE-WAITS.md). Startup is still
slow. Repeated background launches have a separate Error 237 case.

## The page we can avoid

The [earlier failure](EOU-ATTACK-TIMING.md) happened sooner than the
allocation size suggested. A fresh [control trace](../build/contrib-cap/openFail/run.log)
showed carry set and B = 207 on return from I$Open, before I$SetStt
could call Install. SCF asks for a 256-byte input buffer on open.
The player never reads from the sound device. Repeated opens also
competed with the reader for pages and once stopped the disk job.
That experiment was discarded.

Follow [CCT_OPEN_SOUND](../build/contrib-launch/rebuild/cct_os9.asm#L1795)
and [Install](../build/contrib-launch/rebuild/cctinstall.inc#L57).

1. Keep the F$Load link. I$Attach takes the descriptor name cctq
   without a slash. IOMan allocates 31 bytes of driver storage and
   calls Init without opening a terminal path.
2. Install asks for one system page. If attachment returns 207,
   yield for one tick in user state and retry up to 16 total attempts.
   This bounds attempts, not elapsed time. Check for cancellation
   between tries. Other errors return immediately.
3. The new Pending word points to the temporary service page.
   [Request](../build/contrib-launch/rebuild/cctinstall.inc#L163)
   checks the owner. CCT_Install transfers cleanup to the player by
   clearing Pending and the reverse pointer. If the claim fails,
   [Detach](../build/contrib-launch/rebuild/cctinstall.inc#L30)
   checks both service entries before removing the unclaimed page.
4. I$Detach releases IOMan's link. [Load](../build/contrib-launch/rebuild/cctinstall.inc#L203)
   checks the player's saved DAT entry against the original physical
   block before copying Playback. Keep five pages, release the rest
   and drop the player's load link. Release still tears down on exit.

## What ran

Patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, stock EOU 1.0.1
with EmuDsk. GShell, Calculator and Calendar stayed open. Each row
used a fresh boot, 3,200 open/read/close cycles starting at 120 s,
a long song, a directory listing and a short replay.

| Player command time | Attach attempts | Prepare to Start | Reads during music | Ordered writes |
|---|---:|---:|---:|---:|
| 132 s | 8 | 92.239 s | 2,095 | 98,077 |
| 147 s | 2 | 91.908 s | 2,002 | 98,077 |
| 161 s | 1 | 94.108 s | 1,840 | 98,077 |
| 132 s, generated dense OPL | 8 | 86.904 s | 2,127 | 131,860 |

The [original launch order](../build/contrib-launch/launch.lua)
recovered seven internal 207 returns. All 3,200 reads completed.
The 92.239 seconds measure queue filling alone. From the first
attachment to playback took about 112 seconds. Launch latency remains
the largest practical limitation. The three real-song runs had no
collapsed positive key intervals. Peak attack lateness was about 107.51 ms.

- **PASS** for the ordinary directory test, cancellation with and
  without competing reads, restart, wrap, spacing, channel overlap and
  2,613 mixed-chip bus operations. No queue starvation or 246.
- **PASS** for the usual twelve-minute run with the disk job started
  after music. All 263,720 writes arrived in order through 141 refills.
  6,165 of 6,400 reads overlapped playback. Peak lateness was 51.391 ms,
  longest callback 2.659 ms, 86 writes in four callbacks.
- **PASS** for a deliberately rejected claim followed by a valid
  replay. A separate test-only build requested an unavailable 8 KiB
  instead of one page. Two launches stopped after 16 attempts each
  without starting playback or leaving service entries behind.
- **PASS** for unchanged boot helper, Startup and OS9Boot and restored
  allocation, service, IRQ and DAT snapshots on the successful runs.
  The driver is 1,707 bytes, CRC EB8776. The player is 8,873 bytes,
  CRC 186056. The descriptor CRC remains DC1855. The gate uses
  254 bytes of a 255-byte copy limit. Playback and data still leave
  three bytes spare in five pages.
- **FAIL** for repeated background commands from the same Shell with
  no intervening command while diskstress was also in the background.
  The [second and third attempts](../build/contrib-launch/traceRounds/run.log)
  returned 237. The longer failed sequence also left a changed memory
  map. The [Shell+ investigation](EOU-SHELL-237.md) reproduced the
  failure with a directory job and traced the extra descriptor pages.
  Eight
  consecutive foreground plays during reads and a ninth after passed.
  Eight background plays with an intervening [dir /h1 command](../build/contrib-launch/interleave.lua)
  after each also passed and restored the original maps.
- **NOT RUN** on physical CoCo, CoCoSDC, 6809, 512 KiB or PAL.
  No listening claim. Forced termination can still bypass cleanup.

[Checks](../build/contrib-launch/checks.txt) ·
[Original launch allocation trace](../build/contrib-launch/launch/alloc.csv) ·
[Replay screen](../build/contrib-launch/launch/replay.png) ·
[Module identities](../build/contrib-launch/rebuilt-ident.txt)

## Repeat or roll back

Use this research checkout with the contribution commit available.
Omit launch and rebuild both files to return to the previous pair.

```sh
out=$(sh scripts/build-eou-checkpoint.sh launch)
source scripts/toolshed.sh
"$tool" ident "$out/build/cctplay" "$out/build/cctsound"
python3 scripts/check-eou-refills.py --minutes 6 --generate "$out/long"
```

Use the [disposable disk setup](EOU-ERROR-246.md#reproduce) with
the new pair and the 3,200-read utility. From Shell with the desktop
and widgets running, launch the reader first. Allow about 12 seconds
after starting it before issuing the third command.

```text
load /h1/diskstress
diskstress /h1/huge &
/h1/cctplay /h1/long &
```

After both finish, unlink the one explicit load of diskstress,
run dir /h1 and play /h1/single. Do not preload the sound driver.
Recheck prepared local captures from the research checkout.

```sh
cd build/contrib-launch
python3 ../../scripts/check-eou-launch.py launch later last dense
python3 ../../scripts/check-eou-gates.py --attacks --require-separated launch later last
python3 ../../scripts/check-eou-gates.py dense
python3 ../../scripts/check-eou-refills.py --minutes 12 --budget 22 double22
bash review.sh
```

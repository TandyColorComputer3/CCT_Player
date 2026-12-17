# Keeping two pages available to the disk reader

**PASS in MAME for the repeated launch that stopped diskstress.**
The [research patch](../tools/cct-eou-handoff.patch) follows the
[disk-first change](EOU-DISK-FIRST.md). It changes startup only.
Use the player and driver together. No changes to the boot, reader,
interrupt masks, priorities, queue size or playback polling.

## What failed

The [Shell+ experiment](EOU-SHELL-237.md) collected each finished job
with W. Even then the eighth background play could stop the reader.
On a [fresh control](../build/contrib-reader/timed/alloc.csv), IOMan
took page $44 and the service took $43. I$Attach returned to user
state with both pages held. OS-9 ran PID 8, which took $40 and failed
its next 256-byte allocation at 440.027 s. Its last read counter was
378. A successful song and clean final memory map missed the failure.

## Follow the ownership change

1. [Attach](../build/contrib-handoff/src/cctinstall.inc#L29) uses
   IOMan's existing page. The temporary service points to code in the
   linked driver. Both dispatch entries must be free.
2. [CCT_CLAIM](../build/contrib-handoff/src/cct_os9.asm#L1831) passes
   the device entry to [Install](../build/contrib-handoff/src/cctinstall.inc#L81).
   Check the device table, driver, single attachment and process owner
   before allocating the second page. If the reader already needs it,
   detach, yield in user state and retry only 207. The limit remains
   16 attempts including the first. A rejected claim removes the
   temporary service on detach.
3. On success the service moves to the new page. Saved A becomes one
   so the player owns cleanup. [Finish](../build/contrib-handoff/src/cctinstall.inc#L210)
   runs from that page and calls I$Detach **inside the same service call**.
   This matters because detaching can unmap the driver. Returning to
   user mode between these steps allowed the original failure.
4. The player's F$Load link still holds the source for the existing
   five-page playback copy. The claim command changed from $8D to $8E
   so an older player cannot accidentally detach twice.

In the [new trace](../build/contrib-handoff/collect/alloc.csv), the
eighth claim backed off three times. It got $43 at 441.494 s and
[returned](../build/contrib-handoff/collect/run.log) at 441.504 s.
The reader reused $44 at 441.538 s and got $40 at 441.630 s.

## Regression results

Fresh patched Mega Mini MAME 0.289 sessions, NTSC HD6309, 2 MiB,
stock EOU 1.0.1 and EmuDsk. GShell, Calculator and Calendar stayed
open. [Checks](eou-handoff-checks.txt) include boot helper,
Startup, OS9Boot, IRQ, service, allocation and DAT comparisons.

| Test | Observed result |
| --- | --- |
| [43-second spacing](../build/contrib-handoff/collect/run.log) and [repeat](../build/contrib-handoff/repeat/run.log) | PASS twice. Eight background songs, all 3,200 reads and foreground replay each time. 14 internal player retries per run. |
| [35 seconds](../build/contrib-handoff/waited/run.log) and [eighth launch shifted](../build/contrib-handoff/shifted/run.log) | PASS both, same counts. |
| Three long disk-first launches | PASS, 98,077 ordered writes and 3,200 reads each. Queue fill took 95.6–98.0 s. Peak attack delay still reached 107.511 ms. |
| [Six-minute dense OPL](../build/contrib-handoff/dense/run.log) | PASS, 131,860 ordered writes, 3,200 reads. |
| [Twelve-minute refill](../build/contrib-handoff/double22/run.log) | PASS, 263,720 ordered writes, 6,400 reads, 141 refills, no 246. An 86-write burst used four callbacks. Peak callback 2.659 ms. |
| Directory commands, external cancellation and restart | PASS, final tables restored. |
| Old player with new driver | PASS, rejected claim, restored service tables, valid replay. |
| [Forced 8 KiB request in place of 256 bytes](../build/contrib-handoff-fault/shortage/run.log) | PASS, two clean failures after 16 attempts each, no playback started. |
| Uncollected jobs | Error 237 still reproducible. W and replay worked. In one run $3F was occupied only during the failed launch, not by the retained descriptor itself. |

[Module identification](EOU-CHECKPOINT.md#build-from-the-research-checkout) shows
cctplay 8,876 bytes (+3), CRC 3D988C, data 1,968. CCTSound 1,753
bytes (+46), CRC 230D73, storage 35 bytes (+4, still one page).
Descriptor CRC DC1855. The copied entry shrank from 254 to 237 bytes.
All 1,181 resident playback bytes match the prior build.

## Repeat or roll back

From the research root, build a clean copy. For rollback choose launch in place of handoff
and replace both files after exiting the player.

```sh
out=$(sh scripts/build-eou-checkpoint.sh handoff)
source scripts/toolshed.sh
"$tool" ident "$out/build/cctplay" "$out/build/cctsound"
```

Use the [disposable test setup](EOU-ERROR-246.md#reproduce) and the
[43-second schedule](../mame/eou-reader-launches.lua). Load
/h1/diskstress once and start `diskstress /h1/huge &` at 120 s.
Run `/h1/cctplay /h1/single &` at 132 s and every 43 seconds for
eight launches. Enter W 32 seconds after each launch, after completion.
Collect the reader, unlink diskstress, list /h1 and replay without &.
The observer logs carry and B at the return from the claim ($19FA
in this player) as well as I$Attach. Recheck the prepared local lab
with the following commands. Generated captures stay outside Git.

```sh
cd build/contrib-handoff
bash go.sh fresh collect
python3 ../../scripts/check-eou-shell.py waited fresh
bash review.sh
```

**NOT RUN** on physical CoCo, CoCoSDC, 6809, PAL or 512 KiB.
No listening result. Other memory loads can still exhaust available
pages. Forced termination can bypass player cleanup.

# Reusing the same Shell after background playback

**Error 237 reproduced in MAME.** On this loaded desktop, collect each
finished background job in the Shell+ window that launched it. For example,
after the first song has finished, type the single letter `W` at the
prompt before starting the next one.

```text
/h1/cctplay /h1/single &
W
/h1/cctplay /h1/single &
W
```

Shell+ CmdW calls F$Wait once. It can wait if nothing has finished and
can collect a different child. A failed launch that created a child also
leaves a status. In the two-job reproduction below, the first W displayed
the pending Error 237 from PID 10. The second collected PID 9. See the
[Shell screen](../build/contrib-shell/probe/wait2.png).
A foreground command is simpler when background operation is unnecessary.

## Why a finished job matters

The [disk-first build](EOU-DISK-FIRST.md) is unchanged. Start at
CCT_OPEN_SOUND. F$Load succeeded in both failures. I$Attach returned
carry set with B = 237 (E$NoRAM) before playback began.

1. With diskstress running as PID 8, Shell PID 6 retained a finished
   [PID 9](../build/contrib-shell/probe/one.csv). Its Dead bit was set
   and all eight user mappings were empty. Its two descriptor pages
   remained allocated at $41–$42.
2. The [next player](../build/contrib-shell/probe/failed180.csv) got
   pages $3F–$40. Page $3F lies in the $2000–$3FFF window. System DAT
   slot 1 changed from $333E (free) to $0020, leaving no free system
   slot for linking the driver. This matches the Level II kernel's
   F$FreeHB system-map failure path. The trace observes the return
   from I$Attach, not the internal kernel branch.
3. Substituting `dir /h1 &` for the first song caused the
   [same failure](../build/contrib-shell/control/failed179.csv) on the
   very first player launch. The retained descriptor was at $43–$44.
4. [One W](../build/contrib-shell/probe/wait1.csv) removed PID 10 and
   freed slot 1. [Two](../build/contrib-shell/probe/wait2.csv) cleared
   both finished children. The next play succeeded with the reader
   still running. Only the parent can collect its child. Retrying 237
   inside cctplay cannot collect a sibling.

## Stock EOU results

Fresh disposable 6309, 2 MiB Mega Mini MAME sessions with GShell,
Calculator and Calendar open. Same player CRC 186056, driver EB8776
and descriptor DC1855. Each run checked the boot helper, Startup,
OS9Boot and staged modules. The one-second OPL2 fixture has 13 writes.

| Schedule | Result |
| --- | --- |
| [Player first](../build/contrib-shell/probe/run.log) and [directory first](../build/contrib-shell/control/run.log), no W before second job | FAIL on second job as expected. PASS after two W commands, 3,200 reads and foreground replay in both. |
| [Eight play/W pairs](../build/contrib-shell/waited/run.log), starts requested 35 seconds apart | PASS with 3,200 reads, foreground replay and restored allocation, DAT, IRQ and service snapshots. |
| [First seven at 43-second intervals, eighth 8 seconds earlier](../build/contrib-shell/shifted/run.log) | PASS with 3,200 reads, foreground replay and restored snapshots. |
| [43 seconds apart](../build/contrib-shell/collect/alloc.csv), [repeated](../build/contrib-shell/repeat/alloc.csv) | FAIL twice. No 237, all songs finished, but the disk reader stopped early. |

The interval is a test variable, not a recommended delay. In both failed
runs the eighth player recovered from a transient 207. I$Attach succeeded
at 439.931 s. PID 8 then failed a 256-byte allocation at 440.027 s,
before PID 9 obtained its 8 KiB run at 440.044 s. The last observed
read counter was 378. Restored final maps alone miss this failure.
The [startup follow-up](EOU-READER-207.md) closes the gap between
allocating the service page and detaching. Both repeats passed with
the revised pair. Physical CoCo and listening tests NOT RUN.

## Recheck the local captures

The [observer fragment](../mame/shell-children.lua) goes inside
snapshot(name) in the local owner probe. It reads the descriptor table
even when the process module is gone. The [checker](../scripts/check-eou-shell.py)
uses this fixture's PID assignments and the local I$Attach return trace.
The generated media and logs stay outside Git.

```sh
cd build/contrib-shell
# Optional fresh run with a new output directory
# bash go.sh fresh waited
# python3 ../../scripts/check-eou-shell.py waited fresh
python3 ../../scripts/check-eou-shell.py probe probe
python3 ../../scripts/check-eou-shell.py control control
python3 ../../scripts/check-eou-shell.py waited waited
python3 ../../scripts/check-eou-shell.py waited shifted
python3 writes.py probe control waited shifted collect repeat
# Both should flag incomplete reads on this build.
python3 ../../scripts/check-eou-shell.py waited collect
python3 ../../scripts/check-eou-shell.py waited repeat
```

For a new run use a fresh directory and pass probe, control, waited,
shifted or collect as the second argument to go.sh. The local go.sh wrapper
loads /h1/diskstress, starts `diskstress /h1/huge &` at 120 s and
requests the first short job at 132 s. After the reader exits, collect
its status, unlink diskstress, list /h1 and replay in the foreground.
No player or boot rollback is needed. Omit the observer for normal use.

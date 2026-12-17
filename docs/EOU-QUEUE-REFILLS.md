# CCT_Player under sustained disk reads

December 16, 2026 • Local contribution 2af51fd • **FAIL for release**

Two independent problems remain on the stock EOU desktop. An ordinary
directory listing can fail for lack of a system memory page. When there
is room to run the disk task, continuous reads can keep the player from
replacing music as quickly as the clock consumes it.

## What a user sees

1. **Error 207 during playback.** Start `gshell`, open Calculator and
   Calendar, switch to Shell and play a 41-second OPL2 test with
   `/h1/cctplay /h1/long &`. Run `dir /h1` twice during the song and
   once after. Both in-song listings succeeded with f042acd. Both
   failed with 2af51fd. The listing after playback succeeded.
2. **Error 246 during continuous reads.** With enough room for both
   jobs, the twelve-minute dense OPL3 test fell silent at 5:53.839.
   The disk job continued. The player returned its resources and
   played the short restart track successfully. This was a deliberate
   mute on an empty running queue. The disk job had no read errors.

The previous build is an interruptible intermediate version. These
comparisons do not describe Todd's original release or the physical
CoCo.

## Why the directory failed

The matched short-song runs left five unmarked system pages above
slot 1 on f042acd and two on 2af51fd. On 2af51fd Shell acquired
the last two pages at $4000. The directory process then requested
256 bytes. The allocator rejected the system slot occupied by the
sound driver and returned 207. There were still 205 free physical
8 KiB blocks at the live snapshot. A larger music queue would not
free a system slot.

A separate direct launch of the disk test with a six-minute song also
returned 207 before the first read. Preloading just the disk program
or starting it first did not solve the two-job launch.

## What the timing tests show

To isolate timing, run `ex gshell` on a fresh boot. Open Calculator and
Calendar and switch to Shell. Replacing the first Shell saves two pages.
Use `load /h1/diskstress` before the player starts. Only the test job is
preloaded. The player loads its own cctsound companion as usual. Run
`/h1/cctplay /h1/long &` and then `diskstress /h1/huge` with playback
under way. This is a test configuration, not a required setup for users.

| Input | Disk work | Writes delivered | Time to mute | Result |
|---|---|---:|---:|---|
| 6 min dense | None | 131,860 / 131,860 | 359.998 s | PASS |
| 6 min dense | 3,200 continuous | 131,860 / 131,860 | 359.998 s | PASS |
| 12 min dense | None | 263,720 / 263,720 | 719.978 s | PASS |
| 12 min dense | 3,200 continuous | 129,600 / 263,720 | 353.839 s | FAIL |
| 12 min dense | 6,400 continuous, two cold runs | 129,600 / 263,720 each | 353.839 s | FAIL |
| 12 min dense | 3,200 with a sleep between reads | 263,720 / 263,720 | 719.978 s | PASS |
| Physical test disk's song with its default repeat | 3,200 continuous | 98,077 / 98,077 | 309.999 s | PASS for order and completion |

The generated dense stream contains four or eight copies of a 90-second
test. Each copy has 61 simultaneous writes every sixth of a second and
a final group. The workload repeatedly opens a 2 MiB file, reads 256
bytes and closes it. The spaced control adds `F$Sleep` with X = 9 to
the disk job only. It completed 3,054 reads during playback, covering
all 141 refills. The continuous twelve-minute failure followed 3,050
reads in less than half that playback time. Read rate matters.

The six-minute run had 3,084 reads and 58 of 59 refills during the
read job. A second test used ordinary `gshell`, replaced one Shell
with `ex /h1/cctplay /h1/long` and ran the preloaded disk task from
another Shell. Both widgets stayed open. That run finished in
360.014 s with 56 refills during reads. Replacing a Shell changes
the final process and memory counts.

The queue starts with 24 blocks of 1,600 records. In the failing run,
57 additional full blocks arrived before the queue emptied. That is
91,200 new writes in 353.839 seconds, roughly 258 per second against
366 consumed per second. The next block was borrowed but never
published in time. The IRQ muted after the exact ordered prefix of
129,600 writes. Driver termination followed about 5.06 s later.
The same workload also exhausted the queue without GShell or
widgets, at 196.504 s. Desktop activity alone does not explain it.

On the music test, 37 refills overlapped reads. Compared with its
no-read control, the largest difference in corresponding write times
relative to the first write was 0.45 ms. The programmed waits total
309.545 s. The first melodic key arrived about 419 ms after the first
setup write and later writes could still be 157 ms late relative to
that key. Correct order and completion do not establish audio quality.

## Scope and next checks

Patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, EOU 1.0.1 and
EmuDsk. Stock boot helper, OS9Boot and Startup compared byte for byte
on disposable copies. The player, driver and descriptor CRCs were
5BD8B7, E9CD2A and DC1855. The matched tests restored the allocation,
system DAT, IRQ/VIRQ and service snapshots after a subsequent directory
command. All compared playback runs ended in mute and accepted a short
replay. No timing, priority or boot changes were made.

The [local evidence report](../build/contrib-refills/REPORT.html)
links the raw reads, queue publications, screenshots and bus checks.
It lives in ignored build output. From `build/contrib-refills`, replay
the matched synthetic trials with fresh destination names.

```sh
DESKTOP="ex gshell" bash run.sh six-new refills.lua 578
(cd double && DESKTOP="ex gshell" bash run.sh twelve-new refills.lua 952)
python3 verify.py six-new double/twelve-new
python3 checks.py
```

**Next** restore normal directory access first. Then measure where the
user process loses time between Borrow and Publish. Preserve the bounded
IRQ and retest the same twelve-minute workload. [Earlier stock memory
work](OPL-STOCK-BOOT.md) documents why free physical blocks alone do
not predict system allocation success.

**NOT RUN** on physical hardware, real floppy NMI, CoCoSDC, PAL,
6809 or 512 KiB. The emulator captured register writes with audio
output disabled. Actual listening and cancellation under sustained
reads remain open.

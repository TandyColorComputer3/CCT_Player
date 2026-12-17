# Keeping the OPL queue supplied during disk reads

**PASS for the Error 246 regression in MAME.** The
[refill patch](../tools/cct-eou-246.patch) goes on top of the
[Error 207 fix](EOU-ERROR-207.md). It changes the player and walkthrough
only. The sound driver, descriptor, queue size, interrupt budget,
polling and process priority are unchanged. Physical CoCo testing is
**NOT RUN**. The [allocation follow-up](EOU-8K-ALLOCATION.md) explains
the one retained block observed below.

## What changed

Start at Todd's `VGM_CMD_CHIP_1` or `VGM_CMD_CHIP_2`. Each saves its
opcode before fetching the operands, since a register and its value
may come from different 8 KiB mappings. The first write still goes
through `CCT_QUEUE`. If the next opcode matches, `CCT_OPL_MORE` can
copy a complete register/value pair with the same deadline and bank.
No commands are discarded. A wait, a bank change, a signal, a split
command or the last free record sends control back to the regular
decoder. Only `CCT_PUBLISH` hands a block to the clock.

The earlier [refill tests](EOU-QUEUE-REFILLS.md) showed the clock
consuming the queue faster than the decoder could refill it. In a
matched 65-second window (140–205 s), the player accumulated about
1.69 s of user-task intervals over 100 µs with the 207 fix versus
2.33 s before it. OS-9 often gave it less time than it needed. In the
failing run the next borrow usually took less than 1 ms once there
was room. The long delay was between borrowing and publishing.
These measurements do not establish why the scheduling changed.

For the same 61-write groups, time between the first and 24th
publication before playback fell from 4.923 to 2.331 seconds. The
player grew 69 bytes to 8,842 bytes and uses six more data bytes
(1,968 total). Module CRCs are `47E0DA`, `246E32` and `DC1855` for
cctplay, CCTSound and cctq respectively.

## December 16, 2026 evidence

Patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, EmuDsk, stock EOU
1.0.1. Ordinary GShell with Calculator and Calendar open first unless
specified. The disk job opens a file, reads 256 bytes and closes it
without a sleep. Durations run from first chip write to mute.

| Cold run | Total reads | Reads during music | Ordered writes | Duration | Result |
|---|---:|---:|---:|---:|---|
| 207 fix alone, direct launch | 3,200 | 1,819 | 80,000 / 131,860 | 218.365 s | FAIL, 246 |
| Refill fix, no disk job | 0 | 0 | 131,860 | 359.998 s | PASS |
| Direct disk launch | 3,200 | 3,034 | 131,860 | 359.998 s | PASS |
| Different file staging order | 3,200 | 3,043 | 131,860 | 359.998 s | PASS |
| Matched `ex gshell`, disk job preloaded | 3,200 | 3,029 | 131,860 | 359.998 s | PASS |
| Direct disk launch, two runs | 6,400 | 6,094 each | 263,720 each | 719.978 s | PASS playback, FAIL final allocation map |
| Ordinary GShell, disk job preloaded | 6,400 | 6,095 | 263,720 | 719.978 s | PASS |
| Matched `ex gshell`, disk job preloaded | 6,400 | 6,128 | 263,720 | 719.978 s | PASS |
| Music with its normal repeat | 3,200 | 2,608 | 98,077 | 309.999 s | PASS order and completion |

Each six-minute dense run published 59 refills and each twelve-minute
run published 141. At those publication instants at least 23 of 24
blocks were ready, including the one being consumed. That is a sampled
count. A dense burst could still run up to 82.4 ms late relative to
the first write. The [timing investigation](EOU-BURST-TIMING.md)
isolates that peak and tests a shorter delivery path. These tests
capture registers with audio disabled.

**PASS** for two ordinary directory listings during each of two fresh
short-song runs, listing again afterward, signal stop, restart with the
widgets open and starting the desktop during playback. A stop sent by
a separate command under continuous reads also muted playback. Its
command was injected at 166 s, the stop routine ran at 169.921 s and
driver termination began at 172.074 s. The disk job completed and
the next song played. This includes typing and loading the stop command.
A separate Shell suite checked format and chip playback and BREAK.
A 6,403-write fixture exercised all four OPL command bytes, commands
split after the opcode and after the register, and four queue boundaries.
Boot helper, Startup and OS9Boot matched byte for byte.

## One outstanding allocation

On both twelve-minute direct launches, the final physical map retained
block `$A2`. The traced run returned all 102 song blocks and 24 queue
blocks. PID 10 allocated `$A2` at 135.960 s during launch of the disk
job, after the player (PID 8) had acquired its blocks. System pages,
service entries, IRQ/VIRQ and system DAT returned to their initial values.

A sleeping process holding 126 blocks reproduced the extra allocation
without loading cctplay or cctsound. Reducing that control to 48 blocks
or running the disk command alone restored the map. The
[follow-up trace](EOU-8K-ALLOCATION.md) identified IOMan's temporary
module cleanup and verified three ways to avoid the duplicate load.
The player must not free another process's memory. Forced kill remains
untested and can bypass normal service cleanup.

## Reproduce

From the research checkout with the local contribution commit available,
build in a new directory. To roll back only this change, omit the second
patch. The stock boot does not need any change.

```sh
out=$(sh scripts/build-eou-checkpoint.sh 246)
source scripts/toolshed.sh
"$tool" ident "$out/build/cctplay" "$out/build/cctsound"
python3 scripts/check-eou-refills.py --generate "$out/dense6.vgm"
python3 scripts/check-eou-refills.py --minutes 12 --generate "$out/dense12.vgm"
```

The generated groups are silent register traffic. Use the research
observer for timing and a familiar song for listening. In the captured
setup cctsound is in the execution directory, and the player, song,
disk job and read target are on a disposable /h1. With both widgets
open, run `/h1/cctplay /h1/long &`, then `/h1/diskstress /h1/huge`
during playback. Check both completion messages, `dir /h1` and a
fresh replay. The local harness uses separate paths for each run.

```sh
(cd build/contrib-246 && bash bench.sh six-new busy.lua 580)
(cd build/contrib-246 && TRACK=rebuilt12 DISK=disk6400 bash blocks.sh double-new wide.lua 955)
python3 scripts/check-eou-refills.py build/contrib-246/six-new
python3 scripts/check-eou-refills.py --minutes 12 build/contrib-246/double-new
```

The [local report](../build/contrib-246/REPORT.html) links the code,
test logs and allocation checks. The [checker](../scripts/check-eou-refills.py)
verifies the generated fixture, overlapping processes, reads, ordered
writes, duration and publication counts. It deliberately reports playback
separately from memory cleanup. Local captures and media stay out of Git.

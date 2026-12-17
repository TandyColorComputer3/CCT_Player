# Where the extra 8 KiB went

**CCT_Player returned all 126 blocks** in each twelve-minute run.
The extra block belonged to a temporary copy of the disk utility.
Stock EOU left it marked in use when Shell launched the utility by
full path under high memory use. We reproduced the same failure with
the player and audio driver absent.

**Keep the player unchanged.** Only the loader knows which temporary
blocks it owns. Having the player release another process's block would
risk damaging a running program. For sustained disk tests, launch the
utility by module name. The song and data paths can stay as they are.

## Repeat the clean run

Use the [Error 246 build and generated twelve-minute fixture](EOU-ERROR-246.md#reproduce)
on disposable test media with the 6,400-read version of `diskstress`.
Keep GShell, Calculator and Calendar open. In Shell, start the music
and issue the next two commands while it plays.

```text
/h1/cctplay /h1/long &
load /h1/diskstress
diskstress /h1/huge
```

After the disk job returns and the player finishes, release only the
link created by the successful `load` above. Check the directory and
restart the player.

```text
unlink diskstress
dir /h1
/h1/cctplay /h1/single
```

This leaves the execution directory alone. The load and unlink are
for the test utility only. There is no new CCT_Player startup step.

## Evidence from eleven cold boots

Patched MAME 0.289 with Mega Mini OPL3 emulation, NTSC CoCo 3, HD6309,
2 MiB, EmuDsk and stock Level II EOU 1.0.1. Each run used fresh working
media. GShell and both widgets were present in the process snapshots
through the final check. The helper disk, Startup and OS9Boot matched
byte for byte. The modules read back from disk matched the combined
[207](EOU-ERROR-207.md) and [246](EOU-ERROR-246.md) build. CRCs were
`47E0DA` for cctplay, `246E32` for CCTSound and `DC1855` for cctq.

### Four identical music workloads

Each row completed 6,400 open/read/close cycles. The middle column counts
only reads that overlapped playback. The last column compares physical
memory with the starting map after the directory check and again after
restart.

| How Shell found diskstress | Reads during music | Physical map |
| --- | ---: | --- |
| [Full path, /h1/diskstress](../build/contrib-8k/doublePath/loader.csv) | 6,094 | FAIL, block `$A2` retained |
| [By name in CMDS on the disposable VHD](../build/contrib-8k/doubleName/loader.csv) | 6,090 | PASS |
| [By name after chx /h1](../build/contrib-8k/doubleChx/loader.csv), then restore /dd/cmds | 6,098 | PASS |
| [Load once, run by name, unlink](../build/contrib-8k/doubleLoad/loader.csv) | 6,101 | PASS |

**Playback PASS in all four.** Each delivered 263,720 ordered OPL3
writes in 719.978 seconds, completed 141 refills with at least 23 ready
at publication, muted and replayed all 13 expected writes. No 207 or
246 occurred. The player returned the exact 102 song blocks and 24
queue blocks it acquired. System pages, service entries, IRQ/VIRQ and
system DAT matched the starting snapshots, including in the failing row.

In the [explicit-load measurement](../build/contrib-8k/doubleLoad/result.json),
139 of 141 refills overlapped the disk job. Individual writes ranged
from 50.98 ms early to 82.35 ms late relative to the first write and
the fixture's sample times. Reliable delivery still leaves timing jitter.

### Five controls without music

A sleeping test process held blocks while the utility completed ten
reads. It returned every block it acquired.

| Blocks held | Launch | Temporary block before and after cleanup | Map |
| ---: | --- | --- | --- |
| 48 | Full path | `$53` changed from 1 to 0 | PASS |
| 126 | Full path | `$A1` stayed at 1 | FAIL |
| 126 | CMDS, chx and explicit load in three separate runs | No duplicate in any run | PASS |

### Two short playback checks

**PASS** with two directory listings during playback and **PASS** with
`S$Intrpt` cancellation. The first delivered 520 ordered writes. The
second delivered 233 before mute. Both restored the maps and completed
the 13-write replay.

## How the trace identifies the owner

In the full-path music run, the player was PID 8. At 135.830 s the
loader validated the disk utility in block `$A1`. At 135.966 s PID 10
presented another copy in `$A2`. `F$VModul` reported the module was
already known (`E$KwnMod`, `$E7`). Back in Shell's context, IOMan had
one temporary block to return. The [loader trace](../build/contrib-8k/doublePath/loader.csv)
shows its allocation marker immediately around that operation.

```text
time         event   PID   block   count   marker
135.9701482  return    6     A2       1       1
135.9701521  after     6     A2       1       1
```

An allocation marker of 1 means the block is still occupied. It was
the only difference in the captured allocation map after replay.
The explicit-load run used the same block `$A2` successfully for the
first copy. No duplicate needed cleanup.

The read-only observer checked the running IOMan identity and instruction
bytes against the stock boot module (edition 13, revision 6, CRC
`40D032`). In the matching NitrOS-9 reference source, see
`level1/modules/ioman.asm` at `f470fa52`, lines 1828–1831,
`FreeTempBlockLoop`. The loop reads an unsigned block number into A
and uses `clr a,u` to clear its map entry. This addressing mode treats
A as signed. Block `$53` indexes the intended entry. Block `$A2`
means 162, but the CPU uses an offset of −94, so the clear misses the
intended entry. The effect of the misplaced write on other state was
not assessed. This finding applies to the observed loader path and build.

## Checks and limits

The [run table](eou-8k-allocation.csv) records the nine disk cases.
The [local report](../build/contrib-8k/REPORT.html) links screenshots,
traces and the research observer. With the ignored lab captures present,
recheck the measurements from the research root.

```sh
cd build/contrib-8k
python3 check.py
python3 ../../scripts/check-eou-refills.py --minutes 12 doublePath doubleName doubleChx doubleLoad
python3 validate.py dirs cancel
```

`check.py` expects the two recorded failures and verifies the other
nine maps match. The refill checker measures playback separately.
To repeat the explicit-load case in a new local run directory with
the prepared lab tools and media, continue in that directory.

```sh
TRACK=../contrib-refills/double/long DISK=disk6400 bash test-blocks.sh doubleFresh wide-load.lua 955
python3 ../../scripts/check-eou-refills.py --minutes 12 doubleFresh
python3 verify.py doubleFresh
cmp doubleFresh/before.map doubleFresh/settled.map
cmp doubleFresh/before.map doubleFresh/final.map
```

**NOT RUN** on physical CoCo hardware, CoCoSDC, other EOU versions or
smaller machines. The generated OPL3 traffic is silent. Listening with
real music remains a separate check. Forced kill remains untested.
The by-name launch avoids the observed failure. A correction to IOMan
would be separate OS work. No player or boot patch was applied for this
investigation.

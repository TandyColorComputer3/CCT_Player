# Restoring more of a late note

**All 25 previously compressed notes moved closer to the score in MAME.**
They averaged 42.90 ms under disk load, up from 16.20 ms. The score
asks for 65.71 ms on average. This recovers about 54% of the missing
duration. We measured register writes. Physical listening is **NOT RUN**.

The [driver patch](../tools/cct-eou-duration.patch) follows the
[one-tick fix](EOU-NOTE-INTERVALS.md). It changes only CCTSound and
the [walkthrough](../build/contrib-duration/rebuild/MULTITASKING.md).
The player, descriptor, polling, queue and 22-record limit stay the same.

## Follow one note

At 54.402 s in the test score, writes 15,457 and 15,458 belong
71.43 ms apart. The burst driver produced 0.085 ms. One tick gave
15.55 ms. This version gives 48.93 ms.

Start at [CheckTime](../build/contrib-duration/rebuild/cctsound.asm#L414).
The first due write sets the cutoff for this pass. We now remember
its deadline too. If another record reaches the cutoff and is already
due, [Space](../build/contrib-duration/rebuild/cctsound.asm#L497)
compares those two deadlines.

- Up to two ticks apart, retry next tick so dense passages keep moving.
- Three apart, ask OS-9 Clock to come back in two ticks.
- Four or more apart, allow three ticks. If the held record is already
  one tick late, allow two. The cutoff keeps older records in this pass.

For example, a key-on due at 10 reaches the chip at 14. The key-off
due at 14 waits until 17. No loop runs during that wait. The private
timer counts down while OS-9 works. The driver advances its clock by
the elapsed ticks and keeps the score's deadlines. A future record
uses the ordinary countdown. A full pass yields immediately.

The rule uses the spacing of queued writes across all channels. It
does not identify specific notes. It can extend another channel's
note, and sufficiently old events can still arrive together.

## What improved and what got worse

Patched Mega Mini MAME 0.289, NTSC HD6309 at 1.78 MHz, 2 MiB, stock
Level II EOU 1.0.1 and EmuDsk. GShell, Calculator and Calendar remained
open. Two fresh 3,200-read runs produced identical bus and IRQ traces.
2,590 reads overlapped music. All 98,077 OPL3 writes, including one
repeat, matched in order. The idle run differed by at most 0.431 ms
in individual note length.

| Measure under disk load | One tick | This version |
|---|---:|---:|
| Length of the original 25 | 14.87–16.86 ms | 31.56–50.07 ms |
| Mean absolute length error for those 25 | 49.51 ms | 22.80 ms |
| Mean absolute length error for all 8,106 | 16.95 ms | 16.43 ms |
| 95th percentile absolute length error | 40.42 ms | 39.54 ms |
| Positive intervals sharing a callback | 0 | 0 |
| Peak key-on lateness relative to first attack | 107.51 ms | 107.51 ms |
| First write to mute | 309.882 s | 309.882 s |

**243 intervals improved by over 5 ms and 47 worsened by over 5 ms.**
The largest setback was 33.41 ms. A nearby 114.26 ms note at 54.210 s
went from 115.56 to 148.97 ms. Late attacks remain a separate issue.
See the [interactive comparison](../build/contrib-duration/REPORT.html),
[25 recovered intervals](../build/contrib-duration/pairs.csv) and
[47 setbacks](../build/contrib-duration/worse.csv). These compare
key-bit transitions on each melodic two-operator bank and channel.

Why stop at three ticks? In a **host model**, restoring gaps up to four
ticks put five of the 25 back into a single callback and pushed peak
lateness to 155 ms. In **MAME**, a two-tick cap left 32.82 ms average
error on the 25. Allowing three ticks without subtracting the tick
already lost reduced it to 21.47 ms but pushed the longest overshoot
from 46.26 to 60.94 ms. The selected rule keeps that peak at 46.25 ms.

## Regression checks

- **PASS** for [two directory listings during playback](../build/contrib-duration/dirs/dir2.png),
  cancellation with and without disk load, mute writes and
  [replay](../build/contrib-duration/music/final.png). Use the
  [by-name launch](EOU-8K-ALLOCATION.md) for the disk and stop tools.
  The separate full-path loader issue remains open.
- **PASS** for the six- and twelve-minute tests. All 131,860 and
  263,720 writes arrived in order. The longer run had 6,166 of 6,400
  reads during playback and 141 refills. The 86-write burst took four
  callbacks. Peak lateness was 51.377 ms. Neither 207 nor 246 recurred.
  The 45/41-write pressure test still took 6.074 s for 7,741 writes.
- **PASS** for 1, 2, 3, 2 and 4 ticks in the spacing test. Four-tick
  notes after 88 setup writes lasted 50.066 ms at ticks 10, $7FFF
  and $FFFF. Three intentional zero waits stayed together. The mixed
  PSG/GMC/OPL playlist, rest, ending and replay matched all 2,613
  control bus operations.
- **PASS** for unchanged Startup, OS9Boot and boot helper, restored
  memory, service, interrupt and system DAT snapshots. The longest
  twelve-minute callback increased from 2.647 to 2.656 ms. A final
  21 writes plus mute went from 3.118 to 3.126 ms.
- **PASS** for a fresh build matching the tested modules. CCTSound
  grew 13 bytes to 1,623 (CRC `BB1DCB`). Short branches to the same
  targets save 20 bytes. Resident code and data use 1,182 + 95 of
  1,280 bytes. Only **three bytes remain**. The new assembly check
  accepted three extra bytes and rejected four, tested separately
  for code and data. Player CRC `47E0DA` and descriptor CRC `DC1855`
  are unchanged.
- **NOT RUN** on the physical CoCo, CoCoSDC, PAL, 6809 or 512 KiB.
  Still check attack timing, clipped or overlong notes, disk contention,
  clean silence and immediate restart by ear on real hardware.

[Capture checks](../build/contrib-duration/checks.txt) ·
[Build and deliberate overflow tests](../build/contrib-duration/build-checks.txt) ·
[Module headers](../build/contrib-duration/rebuilt-ident.txt)

## Reproduce or roll back

Use this research checkout with the contribution commit available.
Omit `duration` and rebuild for the one-tick control. No boot edits.

```sh
out=$(sh scripts/build-eou-checkpoint.sh duration)
source scripts/toolshed.sh
"$tool" ident "$out/build/cctplay" "$out/build/cctsound"
for f in spacing wrap pressure; do
  python3 scripts/check-eou-gates.py --generate "$f" "$out/$f.vgm"
done
```

Follow the [capture setup](EOU-NOTE-INTERVALS.md#reproduce-without-private-music)
for each synthetic fixture. The spacing test adds 0, 2, 3, 4 or 5
full callbacks of setup before a note. The final case in playback order
is the on-time control. The duration check deliberately fails against
the old one-tick wrap capture. With the prepared local lab, run

```sh
cd build/contrib-duration
python3 ../../scripts/check-eou-gates.py --check-duration spacing wrap
python3 ../../scripts/check-eou-gates.py pressure
python3 ../../scripts/check-eou-refills.py --minutes 12 --budget 22 double22
python3 ../../scripts/check-eou-refills.py --budget 22 six22
bash review.sh
python3 pairs.py
```

The full review and pair comparison also use the earlier local music
captures. Music, working disks and emulator traces stay outside Git.

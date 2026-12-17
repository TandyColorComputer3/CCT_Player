# Limiting consecutive waits in CCTSound

**Keep this as a research option.** The [patch](../tools/cct-eou-cap.patch)
stopped a second extended wait in MAME. It helped six of the
[47 affected notes](EOU-NOTE-OVERLAP.md) and preserved the tick lengths
of all 25 previously compressed notes. The overall gain was small.
Keep the [duration driver](EOU-NOTE-DURATION.md) as the control.

## Follow the second wait

On the three-channel test, a late attack at tick 14 still gets three
ticks. At 17, [Space](../build/contrib-cap/rebuild/cctsound.asm#L512)
finds another due write that would have waited until 19. This time it
uses the ordinary one-tick retry. At 18 one channel stops and another
starts. Both move closer to the score.

| Key interval | Score | Duration driver | Limited retries |
|---|---:|---:|---:|
| B0 | 66.76 ms | 50.07 ms | 50.07 ms |
| B1 | 116.83 ms | 150.20 ms | 133.51 ms |
| B2 | 166.89 ms | 133.41 ms | 150.10 ms |

[Start](../build/contrib-cap/rebuild/cctsound.asm#L355) clears one
private byte per track. Only Space saves a two- or three-tick retry
there. [IRQ](../build/contrib-cap/rebuild/cctsound.asm#L400) shifts
it right once per pass. Either value becomes one and then zero.
The flag expires even on a full pass. Future writes still use their
normal countdown. No new loop, OS call, interrupt mask or chip rule.

## Whole-song result

Patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, stock EOU 1.0.1,
EmuDsk, GShell, Calculator and Calendar. The busy job ran 3,200 reads,
2,590 during playback. Both busy and idle runs delivered 98,077 writes
in order. No positive interval collapsed into one callback.

- Against the duration driver, 12 of 8,106 absolute length errors
  improved by over 5 ms and five worsened by over 5 ms. The same
  notes changed with and without the disk job. The five releases
  moved a tick earlier. Four were consecutive writes 95,553–95,556
  for notes starting near 300.61 s. The largest setback was 16.70 ms.
- Against the older one-tick reference, only two of the 47 moved
  back within the 5 ms threshold. Four others improved but remained
  outside it. The count fell to 45. None of the original 47 worsened
  by over 5 ms relative to the duration driver.
- Mean absolute error fell from 16.430 to 16.415 ms. The 95th
  percentile stayed about 39.54 ms, peak key-on lateness 107.51 ms
  and first write to mute 309.882 s. The original 25 changed by
  under 0.014 ms each under load.
- The host model matched all delivery ticks and counted six chained
  waits before and zero after. Its tick-only prediction of 14 better
  and four worse missed the within-callback timing of actual writes.
  Use the MAME counts above.

[Busy changes](../build/contrib-cap/music-changes.csv) ·
[Idle changes](../build/contrib-cap/idle-changes.csv) ·
[Measurements and checks](../build/contrib-cap/checks.txt)

## Preservation checks

**PASS** for directory listings, cancellation with and without load,
mute writes, replay, rollover, intentional zero waits and 2,613 mixed
chip bus operations. The pressure fixture took 6.074 s. The six- and
twelve-minute tests delivered 131,860 and 263,720 writes. The latter
overlapped 6,166 of 6,400 reads and completed 141 refills. The
86-write burst still took four callbacks with a 22-record ceiling.
Peak lateness was 51.377 ms. Neither 207 nor 246 recurred. Peak
twelve-minute callback time rose from 2.656 to 2.659 ms. The separate
21-write ending with mute rose from 3.126 to 3.129 ms.

**PASS** for unchanged Startup, OS9Boot and boot helper, restored
maps, service and interrupt tables and system DAT. CCTSound is
1,622 bytes (CRC `9FBB60`). Moving Tick into short indexed range
and using local CLRB/RTS success exits saved space. Resident code
and data use 1,181 + 96 bytes, still three bytes spare in five pages.
[Build checks](../build/contrib-cap/build-checks.txt) include deliberate
failures for a sixth page and a gap between Extended and AtStart.
[Player and descriptor](../build/contrib-cap/rebuilt-ident.txt) remained
byte-identical. Physical CoCo, CoCoSDC and listening are **NOT RUN**.

## Rebuild and compare

Use the research checkout with the contribution commit available.
Omit the last patch to return to the control. No boot changes.

```sh
out=$(sh scripts/build-eou-checkpoint.sh cap)
source scripts/toolshed.sh
"$tool" ident "$out/build/cctplay" "$out/build/cctsound"
python3 scripts/check-eou-gates.py --generate overlap "$out/overlap.vgm"
```

Use the [overlap capture procedure](EOU-NOTE-OVERLAP.md#repeat).
The new NTSC duration check expects 3, 8 and 9 ticks. It rejects the
control's 3, 9 and 8. With the prepared local captures run

```sh
cd build/contrib-cap
python3 ../../scripts/check-eou-gates.py --check-duration overlap wrap spacing
python3 ../../scripts/check-eou-gates.py --compare ../contrib-duration/music music
python3 ../../scripts/check-eou-refills.py --minutes 12 --budget 22 double22
bash reviewcap.sh
```

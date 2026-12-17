# Why 47 notes moved farther from the score

The [duration change](EOU-NOTE-DURATION.md) lets a late note sound
longer. All channels share the same ordered queue. When the driver
waits to turn off one note, it can also delay another channel's next
write. The same 47 pairs moved farther from the score with and without
the disk job. Disk traffic was unnecessary to reproduce this effect.

**Investigation only.** Keep CCTSound `BB1DCB`, the 22-record limit,
five resident pages and the existing player. No new playback code,
polling changes or boot edits.

## Follow the three channels

The new [overlap fixture](../scripts/check-eou-gates.py) needs no
private music. It uses register traffic to make the effect measurable.
Start at [CheckTime](../build/contrib-duration/rebuild/cctsound.asm#L414)
and follow [Space](../build/contrib-duration/rebuild/cctsound.asm#L497).

1. At tick 10, B1 starts. Its write plus 87 setup writes fill four
   callbacks. B0 starts at 14, when its release is already due.
2. The one-tick driver releases B0 at 15. The duration driver releases
   it at 17, giving B0 two more ticks.
3. B1 should stop and B2 should start at 17. In the duration driver,
   that callback begins with B0's release, whose deadline was 14.
   The three-tick gap triggers a second wait. Both writes go out at
   19. B2 still stops at 27, so it loses the two ticks B1 gained.

| Key-bit interval | Score | One tick | Duration driver |
|---|---:|---:|---:|
| B0 | 66.76 ms | 16.69 ms | 50.07 ms |
| B1 | 116.83 ms | 116.82 ms | 150.20 ms |
| B2 | 166.89 ms | 166.80 ms | 133.41 ms |

All 94 writes matched in order. This example isolates one way waits
can interact. Only six consecutive extended waits occurred in the
real-song model. A rule for consecutive waits alone has limited reach.

## Real song in MAME

Fresh runs of both drivers each matched their prior bus and IRQ traces
byte for byte. All 98,077 writes matched the VGM with one repeat.
Of 8,106 positive intervals, 243 improved and 47 worsened by more than
5 ms in absolute duration error. Aligning each capture at its first
chip write identifies which endpoint moved.

| Change in the 47 | One tick later | Two ticks later |
|---|---:|---:|
| Release only | 27 | 13 |
| Attack only | 7 | 0 |

Each other endpoint moved at most 5 ms. The saved idle runs have the
same affected write pairs and endpoint classifications. These are
melodic OPL3 key transitions, not measurements of audible envelopes.

**PASS** on patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, stock
EOU 1.0.1 and EmuDsk with GShell, Calculator and Calendar open.
The real-song disk job performed 3,200 reads. The fresh directory
test and replay passed. The 12-minute test delivered 263,720 writes
in order through 141 refills, with 6,166 of 6,400 reads overlapping
playback. The 86-write burst still took four callbacks. Peak lateness
was 51.377 ms and the longest callback was 2.656 ms. No 207 or 246
recurred. Startup, OS9Boot, boot helper and final memory, service,
interrupt and system DAT snapshots matched. Physical CoCo and
CoCoSDC listening remain **NOT RUN**.

[Endpoint CSV](../build/contrib-duration/follow47-shifts.csv) ·
[Capture comparisons](../build/contrib-duration/compare47.txt) ·
[Regression checks](../build/contrib-duration/results47.txt) ·
[Directory screenshot](../build/contrib-duration/dir47/dir2.png)

## Which change is worth testing next?

The local [host model](../build/contrib-duration/predict47.py) matched
the delivery tick of every write for both drivers. It omits time within
an interrupt. The following are predictions relative to the duration
driver, using the same 5 ms threshold. Neither alternative ran in MAME.

| After an extended wait | Of 47 improved | All improved | All worsened |
|---|---:|---:|---:|
| Limit the next immediate retry to one tick | 6 | 14 | 4 |
| Allow all due deadlines on the next pass, still capped at 22 records | 26 | 33 | 74 |

Both retained the tick spans of the original 25 notes. The first
option merits a separate experiment. Its predicted mean improvement
across the song is only 0.017 ms. Check the four new setbacks and the
three-byte resident headroom before adopting more code.

## Repeat

Build the [two versions](EOU-NOTE-DURATION.md#reproduce-or-roll-back).
Generate the same file for both. Follow the
[capture procedure](EOU-NOTE-INTERVALS.md#reproduce-without-private-music)
with the widgets open. The test requires no boot edits.

```sh
python3 scripts/check-eou-gates.py --generate overlap build/overlap.vgm
```

With prepared local captures, run from the research checkout.
The optional `--setbacks` switch takes a new CSV path and refuses
to overwrite a previous report.

```sh
cd build/contrib-duration
for name in overlap47 follow47 idle; do
  python3 ../../scripts/check-eou-gates.py --require-separated \
    --compare "../contrib-gates-bounded/$name" "$name"
done
python3 validate.py dir47
python3 ../../scripts/check-eou-refills.py --minutes 12 --budget 22 double47
python3 verify47.py
python3 predict47.py
```

# The 107 ms attack and the cost of starting under load

**Keep the 22-record interrupt limit. Investigate startup next.** One
of 8,106 melodic attacks exceeded 100 ms of lateness. Both drivers
showed the same peak without a disk job and with reads already active
at the first note. Starting under load exposed two larger problems.

## Follow write 661

The [checker](../scripts/check-eou-gates.py) times the first rising
key bit on each bank and channel, ignoring pitch updates while the
key stays down. Times are relative to the first attack, write 441.
This excludes initial instrument setup and measures chip traffic.
The tests do not measure what the listener hears.

1. The score places write 661 at sample 8,504, or 192.834 ms.
   [CCT_WAIT_SAMPLES](../build/contrib-cap/rebuild/cct_os9.asm#L1526)
   and the queue put 60 writes at sample 8,189 and 53 at 8,504 on
   deadline 12. Both sample times round up to the same 736-sample tick.
2. The first callback serving that group began 216.595 ms after
   the first attack. About 23.76 ms of the peak was already present.
   Setup continued another callback past the first attack and
   [CheckTime](../build/contrib-cap/rebuild/cctsound.asm#L423)
   preserved the first wait. Tick rounding also contributes.
3. Writes 549–661 required six passes of 22, 22, 22, 22, 22 and 3.
   The five intervening ticks cost 83.441 ms. The last write landed
   0.308 ms into its callback, at 300.344 ms. The difference from
   the score was 107.509 ms. The four attacks at sample 8,504 spread
   across 33.06 ms. The CPU did not spend 107 ms inside an interrupt.

The [synthetic fixture](../scripts/check-eou-gates.py) repeats the
timing with dummy setup writes. Bursts of 113, 110 and 113 records
produced six, five and six callbacks and delays of 107.74, 93.09 and
107.44 ms. Removing three dummy writes saves one callback. Dropping
real chip writes is unsafe. Raising the limit would spend more time
in IRQ and needs separate proof against the [interrupt budget](EOU-BURST-TIMING.md).

## Three launch orders

Patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, stock Level II
EOU 1.0.1, EmuDsk. GShell, Calculator and Calendar stayed open.
Fresh runs used the [duration](EOU-NOTE-DURATION.md) and
[limited-wait](EOU-CONSECUTIVE-WAITS.md) drivers. The player, drivers,
boot helper, Startup and OS9Boot were unchanged.

| Order | Observed outcome |
|---|---|
| Player, then disk after the opening (saved control) | Prepare to Start took 2.975 s. The first read came 13 s into the song, too late to test the peak. |
| Player, disk during initial fill (fresh) | Prepare to Start took 54.24 s on both drivers. Three reads fell between the first attack and write 661. Both delivered 98,077 writes in order, with 2,700 of 3,200 reads during playback and all 38 refills under load. |
| Disk active before player launch (fresh) | **FAIL** on both drivers. The first launch failed before playback. After the job finished, the short replay completed. |

With disk activity during initial fill, the limited-wait driver peaked
at 107.509 ms versus 107.510 idle. Across all attacks, the largest
difference from idle was 0.407 ms or less on that driver and 0.433 ms
or less on the duration driver. No queue starvation occurred.

**Disk first needs its own Error 207 investigation.** The
[screen](../build/contrib-cap/attackLoad/busy.png) says the sound
service could not start. The [allocation trace](../build/contrib-cap/attackLoad/alloc.csv)
shows the player's 256-byte request failing with 207 at 136.854 s,
just after a successful 29-byte allocation. This matches the size of
[Install's request](../build/contrib-cap/rebuild/cctinstall.inc#L37).
Confirm the call site and page ownership before changing the installer.
The [short replay](../build/contrib-cap/attackLoad/replay.png) worked
after the reads ended. Final map, service, IRQ and DAT snapshots matched.
A full-song retry after this failure remains untested.

The original directory-during-playback and cancellation captures still
pass. Rechecking the saved 12-minute stress run confirmed 263,720 writes,
141 refills, no 246 and four callbacks for the 86-write burst. Those
checks exercise an already running player. Physical CoCo, CoCoSDC and
listening remain **NOT RUN**.

## Repeat

Use the [capture procedure](EOU-NOTE-INTERVALS.md#reproduce-without-private-music)
with the synthetic VGM as /h1/long. Keep the two widgets open.
The attack check expects the 22-record driver and NTSC timing.

```sh
python3 scripts/check-eou-gates.py --generate attack build/attack.vgm
python3 scripts/check-eou-gates.py --attacks build/contrib-cap/attackTest
```

For the prepared local lab, the [early-load script](../build/contrib-cap/attack-early.lua)
loads the utility, starts the player at 120 s and starts reads at 125 s.
The [disk-first script](../build/contrib-cap/attack-load.lua) launches
the utility in the background at 120 s and the player at 132 s.

```sh
cd build/contrib-cap
bash attack-checks.sh
```

[Measurements](../build/contrib-cap/attack-results.txt) ·
[Early-load log](../build/contrib-cap/attackEarly/run.log) ·
[Failed launch log](../build/contrib-cap/attackLoad/run.log)

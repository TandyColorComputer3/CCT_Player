# Why one OPL write was 82 ms late

**The same write was late with the disk job removed.** At 90 seconds,
25 writes at the end of one test segment and 61 at the beginning of
the next share a deadline. The first five clock callbacks could deliver
only 85 of those 86 writes. Write 33,026 had to wait one more tick.

The [research patch](../tools/cct-eou-bursts.patch) reduces that peak
from **82.35 to 51.42 ms** under sustained reads. It changes CCTSound
and its walkthrough. It leaves the combined [207](EOU-ERROR-207.md)
and [246](EOU-ERROR-246.md) player binary intact.

## What the clock delivered

Four fresh boots of stock NTSC Level II EOU 1.0.1 in patched Mega Mini
MAME 0.289, HD6309, 2 MiB, EmuDsk. Ordinary GShell, Calculator and
Calendar stayed open. Each run loaded the disk utility once. Only the
busy runs executed it. The observer matched each OPL data write to
its VGM sample time relative to the first write, and to the clock
callback that actually delivered it.

| Records per callback | Disk reads during music | Peak late | 95th percentile late | Peak early | Longest callback |
|---|---:|---:|---:|---:|---:|
| 17 | No disk job | 82.335 ms | 44.867 ms | 50.989 ms | 2.637 ms |
| 17 | 6,101 of 6,400 | 82.347 ms | 44.880 ms | 50.975 ms | 2.637 ms |
| 22 | No disk job | 51.407 ms | 33.297 ms | 50.899 ms | 2.678 ms |
| 22 | 6,166 of 6,400 | 51.417 ms | 33.310 ms | 50.889 ms | 2.678 ms |

All four delivered 263,720 writes in order and refilled 141 times.
Both disk jobs completed 6,400 reads. In each busy run, 139 refills
overlapped disk activity and at least 23 blocks were ready at each
refill publication. That count includes the current block and describes
only the sampled instants. The largest time difference between matching
busy and idle writes was under 0.45 ms for each driver.

At 90 seconds the original driver started the burst 1.10 ms early,
then delivered 17, 17, 17, 17, 17 and 1 writes. Its callbacks were
about 16.69 ms apart. The last write arrived 83.45 ms after the first.
The candidate delivered 22, 22, 22 and 20 in 52.43 ms. The other
4,313 groups of 61 writes each took three callbacks instead of four.
The final 25 writes took two with either driver.

## How to read the change

Start in [IRQ](../build/contrib-timing/rebuild/cctsound.asm#L380).
Simply raising the original limit to 18 took 2.732 ms in a separate
mixed-bank test, above the 2.7 ms running target. To make room for
22 writes, the driver spends less time on each group.

1. `Due` tests the four chip operations together. `CCT_End` still mutes
   and `CCT_Gap` advances without touching the chip.
2. [CopyPair](../build/contrib-timing/rebuild/cctsound.asm#L482) copies
   two five-byte records as five words. Four trips through the loop
   fill the same eight-record cache. System slot 5 was borrowed for
   184 µs instead of 273 µs. The original mapping is restored before
   the stack is used.
3. [WriteChip](../build/contrib-timing/rebuild/cctsound.asm#L533)
   tests for OPL first. Both banks still use the original port delays
   and restore the live MPI selection after every write.

The longest regular callback grew by 41 µs in the twelve-minute test.
Summed callback time fell from 36.31 to 31.08 seconds. A separate
21-write final burst plus immediate mute took **3.096 ms** in one
callback. The previous driver split that work across two. These are
measurements of the handler body, not universal interrupt latency bounds.

The driver grew 12 bytes to 1,564 (CRC `758344`). Its 1,123 bytes of
resident code and 91 bytes of data still fit in five 256-byte pages
with 66 bytes spare. The entry page, 24 queue blocks, polling, clock
conversion, process priority, cctplay (`47E0DA`) and cctq (`DC1855`)
are unchanged. The rebuilt modules matched the tested files byte for byte.

## What else passed and what remains

- **PASS** for the six-minute run with 3,200 reads, 131,860 ordered
  writes and 59 refills. Two directory listings during the separate
  520-write OPL2 track, another after exit and a short restart passed.
  No 207 or 246 recurred.
- **PASS** for matching chip and MPI traffic across the PSG, GMC and
  OPL playlist, long rest, final burst and replay. The two builds
  produced identical sequences of 2,613 observed bus operations.
- **PASS** for signal cancellation and replay, including during 3,200
  disk reads with both utilities loaded by name. **FAIL for cleanup**
  when the stop utility was launched by full path under load. The
  [loader trace](../build/contrib-timing/cancelBusy/loader.csv) shows
  the [known duplicate module issue](EOU-8K-ALLOCATION.md) at block
  `$A4`. The by-name repeat restored the full map. Both stopped after
  16,348 ordered writes and replayed all 13 expected writes.
- **PASS for delivery on a real song in MAME.** Under 3,200 reads both
  builds delivered 98,077 writes. From the first setup write, the first
  key-on arrived after 419 ms versus 334 ms. Relative to that first
  key-on, peak lateness among 8,148 key-on register writes fell from
  156.92 to 107.50 ms. These include repeated writes with the key bit
  set. They do not measure audible note attacks.
  The [note interval investigation](EOU-NOTE-INTERVALS.md) checks
  how long the key bit stays on when several deadlines are overdue.
- **Open.** Large bursts still span ticks. The 736-sample approximation
  still allows early writes on long tracks. The silent fixture measures
  register timing. Physical CoCo, CoCoSDC contention, listening, 6809,
  PAL and 512 KiB are **NOT RUN**. Keep this candidate on the research
  branch pending hardware checks.

## Rebuild and recheck

From the research checkout with the local contribution commit present,
apply the patches to a disposable export. Omit `bursts` to restore
the 17-record build with both prior fixes.

```sh
out=$(sh scripts/build-eou-checkpoint.sh bursts)
source scripts/toolshed.sh
"$tool" ident "$out/build/cctplay" "$out/build/cctsound"
python3 scripts/check-eou-refills.py --minutes 12 --generate "$out/long"
```

Use the [by-name disk test](EOU-8K-ALLOCATION.md#repeat-the-clean-run)
with the generated file on disposable media. For the control, omit
only `diskstress /h1/huge`. The [local report](../build/contrib-timing/REPORT.html)
links the captures and checks. Recheck them in the prepared research lab.

```sh
cd build/contrib-timing
bash check-timing.sh
python3 ../../scripts/check-eou-refills.py --budget 22 six22
python3 validate.py dirs cancel
python3 evidence.py
```

The [refill checker](../scripts/check-eou-refills.py) accepts
`--budget 17` or `--budget 22` for these generated bursts and
`--reads 0` for the idle control. The evidence script expects the
one full-path cleanup failure. Media and emulator captures stay local.

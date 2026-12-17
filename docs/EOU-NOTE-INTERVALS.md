# When a late key-on catches up with its key-off

**All 25 intervals that lasted less than 1 ms now span separate callbacks
in the tested song.** Under 3,200 disk reads those intervals increased to
14.87–16.86 ms. The score requests 50–71.43 ms. This is partial recovery.
The test measures the time between register writes. Listening on the
physical CoCo remains **NOT RUN**.

The [research patch](../tools/cct-eou-gates.patch) applies after the
[22-record driver](EOU-BURST-TIMING.md). It changes CCTSound and its
walkthrough. The player, descriptor, polling, queue, stock boot and
22-record interrupt limit stay unchanged.

## What happened

In the saved OPL3 song, 98,077 writes including one repeat contain
8,106 pairs of actual key-bit transitions. Rewriting a pitch with the
key bit still set does not start a new pair. The checker matches each
bank and channel independently and excludes rhythm and four-operator
mode. Every write matched the score in order.

Eight of the 25 pairs had deadlines three ticks apart. The other 17
were four ticks apart. All 25 were sent within one callback both with
and without the disk job. For example, at 54.402 seconds, writes
15,457 and 15,458 were intended to be 71.43 ms apart. The driver got
to the first so late that the second was also due. It sent them just
0.085 ms apart.

Follow [CheckTime](../build/contrib-gates-bounded/rebuild/cctsound.asm#L412).
The first due record sets the first deadline to hold back for this pass.

| Age of the first record | What can go out in this callback |
|---|---|
| Due now | Only that deadline |
| One to three ticks late | That deadline and the next one |
| Four or more ticks late | Records at least two ticks behind the clock |

The driver retains file order and stops at 22 records in every case.
A future deadline still uses the normal countdown. An already due
record outside the allowed group stays at the head until the next
tick. No new calls, memory allocation or chip-specific parsing run
in the interrupt. Very old pairs can still be compressed under overload.

## Why allow older writes together?

A test alternating 45 and 41 simultaneous writes every two ticks
exposed the cost of always restricting catch-up to adjacent deadlines.
The original 22-record driver took 6.041 s. The first separation rule
took 7.543 s. Allowing older work to share a pass reduced that to
6.074 s for all 7,741 writes. That is still about 33 ms longer than
the control. This experiment measures a deliberately crowded stream.

## What changed in MAME

NTSC HD6309 at 1.78 MHz, 2 MiB, patched Mega Mini MAME 0.289,
stock Level II EOU 1.0.1, EmuDsk. GShell, Calculator and Calendar
remained open. The [local report](../build/contrib-gates-bounded/REPORT.html)
links the [25 pairs](../build/contrib-gates-bounded/pairs.csv),
[timing data](../build/contrib-gates-bounded/gates.txt) and
[regression checks](../build/contrib-gates-bounded/checks.txt).

| Real song under disk load | Previous | Candidate |
|---|---:|---:|
| Positive intervals in one callback | 29 | 0 |
| Intervals shorter than 1 ms | 25 | 0 |
| 95th percentile absolute length error | 41.95 ms | 40.42 ms |
| Peak lateness of key-on writes relative to first key-on | 107.50 ms | 107.51 ms |
| First write to mute | 309.882 s | 309.882 s |

Length error improved by more than 5 ms for 142 intervals and worsened
by more than 5 ms for 19. The idle repeat also had zero collapsed
pairs. The largest difference in interval length between the candidate's
idle and busy runs was 0.44 ms. This change does little for late attacks.

- **PASS** for the 207 directory test, ordinary cancellation, cancellation
  during 3,200 reads, and replay. Use the [by-name launch](EOU-8K-ALLOCATION.md)
  for both disk and stop utilities to avoid the known loader problem.
- **PASS** for 131,860 ordered writes with 3,200 reads and 263,720 with
  6,400 reads. The latter completed 141 refills. Its peak lateness was
  51.376 ms versus 51.417 ms previously. The 86-write burst still took
  four callbacks. No 207 or 246 recurred.
- **PASS** across the signed and unsigned 16-bit boundaries. Three
  generated four-tick intervals, at ticks 10, `$7FFF` and `$FFFF`,
  each measured 16.69 ms. Three deliberate zero waits stayed within
  their original callbacks. The mixed-chip playlist, rest, ending
  and replay matched all 2,613 control bus operations.
- **Tradeoffs.** The longest callback in the twelve-minute test fell
  from 2.678 to 2.647 ms. A separate final group of 21 writes plus
  mute grew from 3.096 to 3.118 ms. The driver grew by 46 bytes to
  1,610 (CRC `91A1AB`). Its resident code and data total 1,169 + 93
  bytes, leaving 18 bytes in the existing five pages. Recheck page
  use before adding code. Player and descriptor CRCs remain `47E0DA`
  and `DC1855`.
- **PASS** for byte comparisons of Startup, OS9Boot and the boot helper,
  restored memory, service, interrupt and system DAT snapshots. The
  rebuilt modules matched the tested binaries. PAL, 6809, 512 KiB,
  CoCoSDC and physical sound remain **NOT RUN**.

## Reproduce without private music

From the research checkout with the contribution commit available,
build in a disposable directory. Omit `gates` for the previous driver.

```sh
out=$(sh scripts/build-eou-checkpoint.sh gates)
source scripts/toolshed.sh
"$tool" ident "$out/build/cctplay" "$out/build/cctsound"
python3 scripts/check-eou-gates.py --generate wrap "$out/wrap.vgm"
python3 scripts/check-eou-gates.py --generate pressure "$out/pressure.vgm"
```

These fixtures check register traffic. Stage one at a time as
`/h1/long` on a disposable disk. Run `/h1/cctplay /h1/long &` with
the widgets open. Allow over 18 minutes of emulated time for the wrap
case. The [checker](../scripts/check-eou-gates.py) needs the original
`long`, `run.log`, `irq.csv` and `bus.csv` from the research observer.
Use strict separation only for the multi-tick test cases. A score
can legitimately put short events within a single tick.

With the prepared local captures, recheck from the research root.

```sh
cd build/contrib-gates-bounded
python3 ../../scripts/check-eou-gates.py ../contrib-gates-control/wrap pressure
python3 ../../scripts/check-eou-gates.py --require-separated wrap music idle
python3 ../../scripts/check-eou-refills.py --minutes 12 --budget 22 double22
python3 ../../scripts/check-eou-refills.py --budget 22 six22
python3 validate.py dirs cancel
python3 evidence.py
python3 stats.py
```

To repeat the synthetic captures in the prepared lab, use
`bash go.sh wrapRepeat wrap` and `bash go.sh pressureRepeat pressure`.
Each uses a new directory and private working media. The music and
emulator captures stay outside Git.

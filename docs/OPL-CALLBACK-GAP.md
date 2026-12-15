# Where the 34 ms OPL callback interval comes from

**Reproduced in patched Mega Mini MAME 0.289, December 14, 2026.**
Stock EOU 1.0.1, HD6309, NTSC, 2 MB, EmuDsk. During CLEAR from GShell
graphics to the text Shell, one frame never reaches the bottom border.
That border normally generates the interrupt that drives EOU's Clock.
Every generated border in the measured complete frames reached Clock
and, during playback, the player. **The gap remains.** Physical CoCo
behavior is **NOT RUN**.

## Follow one switch

In the generated dense run, CLEAR went down at 111.024819 s. The last
callback before the gap began at 111.090710 s with 3,025 queued records.
It wrote no pairs and took 85 µs. The next callback began at 111.124734 s.

| Frame | First active line | What happened |
| --- | ---: | --- |
| GShell | 23 | 200 active lines ended at line 223. Clock read the pending border bit and dispatched the player. |
| Switch | 23 | GrfDrv changed `$FF98:$FF99` from `$80:$3D` to `$04:$75` at line 42. The new 225-line body would end at 248. Retrace started at 243, skipping bottom border. |
| Shell | 8 | The 225-line body ended at 233. Clock and the player ran again. |

Two 16.688 ms frames plus the ten-line shift from 223 to 233 predict
about 34.013 ms between borders. Dispatch latency accounts for the small
difference at callback entry. The switch changes border phase by about
0.637 ms. Skipping one callback costs about 16.69 ms of musical time.
This agrees with the first versus fresh launch drift difference on
[both songs](OPL-DENSE-TIMING.md#other-checks-and-limitations).

The model applies the new height immediately in
[GIME update_geometry](https://github.com/mamedev/mame/blob/mame0289/src/mame/trs/gime.cpp#L1618-L1660).
[The scanline routine](https://github.com/mamedev/mame/blob/mame0289/src/devices/video/mc6847.cpp#L419-L458)
tests retrace before bottom border. Only entering that border raises
[VBORD](https://github.com/mamedev/mame/blob/mame0289/src/mame/trs/gime.cpp#L1272-L1276).
The switch frame went from body directly to retrace with IRQ and VBORD
enabled. There was no pending border waiting for the CPU to catch up.

## Controls and cost

Each one-second trace contained 59 complete frames. All five playing
runs recorded 58 borders, 58 Clock acknowledgements, 58 VIRQ entries
and 58 player entries. Both idle controls had 59 borders and 59 Clock
dispatches. Timestamps and intervals below use emulated time.

| Workload | CLEAR (s) | Resolution write line | Clock ACK interval (ms) | Player interval (ms) |
| --- | ---: | ---: | ---: | ---: |
| 11_I_Saw | 111.576 | 65 | 34.003 | 34.0004 |
| 21_Inter | 111.926 | 44 | 34.002 | 33.9993 |
| Generated dense | 111.025 | 42 | 34.012 | 34.0239 |
| Same track, CLEAR 3 s later | 114.029 | 42 | 34.075 | 34.0719 |
| Generated long rest, wrap.vgm | 108.321 | 43 | 34.004 | 34.0010 |
| No player | 111.008 | 16 | 17.888 | — |
| No player, CLEAR 3 s later | 114.012 | 16 | 17.888 | — |

Without playback the write occurred in the top border. The body began
on line 17 and ended at 242, one line before retrace. With playback,
even the long rest crossed this narrow margin. The three VIRQ entries
leading into the generated dense switch each took 569 µs to reach
`D.AltIRQ`, versus 42 µs idle. The player used 85 µs of each 569 µs.
Clock's second call through `D.Poll` used 360 µs each time. This path
adds about 1.58 ms across three dispatches. Other task scheduling can
also affect the switch. Removing only the three 85 µs bodies would save
less than the observed 1.24 ms from body start to the resolution write.

The outer `D.AltIRQ` call spanned two nested dispatches. In the dense
example it entered at 111.057809 s and returned at 111.096743 s on the
same stack. Clock decremented `D.Tick` after returning. That late store
is a poor proxy for interrupt arrival.

## Evidence and reproduction

Use [disposable media](PLAYBACK-OWNER-PROBE.md#reproduce-on-disposable-media)
and fresh directories. The [host observer](../mame/owner-gap.lua) samples
saved video state every 10 µs (maximum observed gap 10 µs). It taps
guest reads of `$FF92` without acknowledging anything itself. It checks
Clock (517 bytes, CRC `972B38`) and GrfDrv (8,167 bytes, CRC `199209`,
`STD >$FF98` at offset `$0707`). The [analyzer](../scripts/analyze-owner-gap.py)
compares complete video frames, guest acknowledgements, Clock entry
and [player callbacks](../mame/owner-probe.lua) against `service.csv`.
Zone numbers 0 through 4 mean top border, body, bottom border, retrace
and vertical blank. The trace starts in a partial frame.

```sh
python3 scripts/make-owner-fixtures.py build/gap-fixtures
(
  export OWNER_LAYOUT=paged OWNER_LOW=1 OWNER_TIMING=dense OWNER_BUDGET=26
  export OWNER_ACTION=widgets OWNER_GAP=1
  track=build/gap-fixtures/dense.vgm
  for delay in 0 3; do
    export OWNER_SWITCH_DELAY=$delay
    run=build/gap-play-$delay
    OWNER_AFTER_WRITE=5 OWNER_REPLAY_MODE=d OWNER_REPLAY_AT=159 OWNER_SECONDS=285 \
      bash scripts/run-owner-probe.sh "$run" d o "$track"
    python3 scripts/analyze-owner-gap.py "$run"
    python3 scripts/check-stock-opl.py --fresh --timing "$track" "$run"
    run=build/gap-idle-$delay
    OWNER_ACTION_AT=61 OWNER_SECONDS=128 \
      bash scripts/run-owner-probe.sh "$run" idle o "$track"
    python3 scripts/analyze-owner-gap.py --idle "$run"
  done
  OWNER_SWITCH_DELAY=0 OWNER_AFTER_WRITE=5 OWNER_SECONDS=1165 \
    bash scripts/run-owner-probe.sh build/gap-rest d o build/gap-fixtures/wrap.vgm
  python3 scripts/analyze-owner-gap.py build/gap-rest
  python3 scripts/check-stock-opl.py --timing build/gap-fixtures/wrap.vgm build/gap-rest
)
```

For private songs use the [dense replay times](OPL-DENSE-TIMING.md#reproduce-and-roll-back)
and zero delay. Inspect `calendar.png`, `window48.png`, `window50.png`,
`directory.png` and, after restart, `replay-directory.png`. They showed
both widgets, GShell, the text Shell and directory results respectively.

**PASS for preservation.** The two song runs and generated dense run
matched their original `service.csv` and `bus.csv` byte for byte.
All 232,670 song writes across four plays matched, with zero underruns.
The same 2,546-byte service occupied ten pages at `$3600` and then
`$2B00`. Launcher, worker, installer and descriptor matched the dense
baseline. The boot disk and startup matched the stock copies. Omit
`OWNER_GAP` and `OWNER_SWITCH_DELAY` to restore the ordinary test.

## Decision and physical checks

The [quiet playback follow-up](OPL-QUIET-POLLING.md#why-the-window-switch-still-matters)
reproduced the missing border with zero player calls and zero polls in
the complete frames around the switch.

Keep the [validated burst cap](OPL-DENSE-TIMING.md#results) and
[memory layout](OPL-STOCK-BOOT.md#fresh-launch-after-eof). A larger
burst cannot generate the missing interrupt. A blind extra tick on CLEAR
would advance music incorrectly when the border survives. Leave the
[shared timer](GIME-TIMER-OWNERSHIP.md), Clock and display code alone.

On a physical NTSC CoCo, after installer review, compare repeated
GShell-to-text switches with both widgets open against text-to-text
switches and uninterrupted playback. Include a regular audible pulse
and a dense song. Record audio and, where available, an independent
time reference for video sync, IRQ and OPL writes. Compare with idle
switches. Listening alone cannot identify a missing VBORD. The MAME
scanline cutoff and physical timing remain separate questions.

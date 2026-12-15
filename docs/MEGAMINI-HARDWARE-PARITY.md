# Mega Mini MAME and physical parity

The local MAME 0.289 `megamini` device is an audio prototype, not a complete
board emulator. The [MAME ymfm source documentation](https://github.com/mamedev/mame/blob/mame0289/3rdparty/ymfm/GeneralInfo.md) describes the shared OPL3 core and timer model; it does not validate this board integration. Source patch and exact build instructions are in
[MAME-MEGAMINI-OPL.md](MAME-MEGAMINI-OPL.md). Upstream MAME commit
`f34f02505e32c1993c6a782b6814232cbfc74e36`; patch SHA-256
`2eff2d8ff963c8524ccecd22d6d8747d7d23c6cd2fc934863b089c9637ce8bff`.

| Feature | Implemented | Test status / limits |
| --- | --- | --- |
| `$FF7F` low-nibble readback and virtual SCS selection | Yes | PASS host-injected readback for all 16 values; physical comparison NOT TESTED. |
| Physical slots 1–4 | Inherited MAME MPI | EOU floppy boot and a `/d1` directory have passed; complete interaction, all slots, CTS high-nibble behavior and live CART routing NOT TESTED. CTS high bits are currently aliased to low two bits. |
| OPL bank ports `$FF50`–`$FF53` | Yes | PASS generated bank-0 and bank-1 writes and separate panned PCM; physical comparison NOT TESTED. |
| OPL reset `$FF54` and timer status | Yes | PASS injected read reset, timer status `$00`→`$C0`, slot isolation, and original-player detection. Reset timing/electrical response physical NOT TESTED. |
| OPL2/OPL3 mode | MAME core | PASS limited generated playback; transition matrix and physical timing NOT TESTED. |
| Stereo jack path | Provisional routing | PASS nonzero panned MAME PCM; DAC channel wiring, physical gain, frequency, distortion and human comparison NOT TESTED. |
| Extended register `$FF42` | Storage/readback only | PASS round trip; analog cart-port switch NOT IMPLEMENTED. |
| Enhanced IRQ, UARTs, separate board timer | NOT IMPLEMENTED | NOT TESTED. OPL chip timer status is distinct from the separate board timer. |
| Timing and bus margins | MAME core and software delays | Host traces are NOT proof of physical reset pulse width or setup/hold timing. |

## Physical comparison procedure

Use generated, non-copyrighted stimuli, identical clock/tick settings and
recorded slot selection on both systems. On the real unit capture the low-level
stereo jack with a known interface at a documented sample rate and levels;
record the corresponding MAME PCM and bus events. Compare timer status and
reset before/after, bank 0/1, OPL2/OPL3 mode transitions, stereo panning,
frequency, duration, envelope and silence. Record environmental setup, device
and oscillator identity, checksums, calibration, sampling uncertainty and
measurement tolerances. Exercise switching back to the disk controller and
confirm its operation before and after audio. Compare only the implemented
subset, then expand. Follow the project physical procedure in
[OPL3-HARDWARE-VALIDATION.md](OPL3-HARDWARE-VALIDATION.md).

Physical measurements, real CoCoSDC I/O, IRQ sharing and subjective listening
are **NOT TESTED** for this comparison. No emulator/hardware parity claim is
supported by a successful musical playback alone.

## Phase 3 timing assumptions

The [Yamaha YMF262 data sheet](https://www.bitsavers.org/components/yamaha/YMF262_199411.pdf)
specifies at least 32 master clocks between address and data writes and at
least 32 clocks before a subsequent address or data write. At an assumed
14.31818 MHz master clock this is about 2.24 microseconds per spacing; verify
the oscillator and actual signals on the target board. Existing `WriteOPL`
retains its address/data delays, full MPI selection save/restore, bank 0/1
ports and per-pair saved CC; no MAME-only acceleration was added. The initial
reset is a read of the board's `$FF54` mapping; physical reset timing, wiring,
slot propagation and electrical behavior remain unmeasured. The driver uses
an OS virtual interrupt, not a claimed board interrupt implementation.

Neither the six-second MAME pair test nor the 12/16-write timing comparison
validates physical bus timing, DAC output, clock drift, reset or interference
with another MPI client. The MAME device does not establish electrical wait
states. Hardware probing and independent OS responsiveness checks are required
before promoting any burst limit.

## Phase 7 hardware boundary

The rolling queue prototype does not address the Mega Mini or perform a
register write; its MAME passes therefore say nothing about chip pacing or
physical parity. The previously documented Yamaha 32-master-clock minima are
chip timing constraints, not a measurement of the board oscillator, MPI slot
switching, 6309 bus wait states, reset behavior, or contention with other
hardware. A future consumer must measure the actual hardware intervals and
bounded interrupt cost on both MAME and the real board. A cycle budget or
larger per-tick count must not be promoted from the synthetic queue results.

## Phase 8: bus-measurement limits

The [Mega Mini manual](https://thezippsterzone.com/wp-content/uploads/2018/12/MEGAmini-manual.pdf)
documents OPL at virtual slot 5 and register-select/data pairs `$FF50/$FF51`
and `$FF52/$FF53`. It also documents a separate programmable timer and enhanced
IRQ facilities at virtual slot 16; its proposed handling must be reconciled
with EOU rather than changing a shared interrupt vector. The current MAME
Mega Mini prototype does not implement that extended timer/IRQ system.

The Phase 8 synthetic benchmark observed a 19-CPU-cycle address-to-data gap
in the emulated system, with the existing conservative LBRN delays. The chip
specification's 32 master-clock minimum is a distinct hardware constraint;
the assumed 14.31818 MHz oscillator is not established by this board manual.
No oscilloscope or logic-analyzer capture establishes board clock, setup/hold,
slot-switching, reset or electrical behavior. The MAME result is not a
physical compatibility claim, nor does it authorize faster writes or a new
hardware-timer service.

## Phase 9: pacing primitive and emulator behavior

The [Yamaha YMF262 data sheet](https://scientific-solutions.com/surplus/parts/ymf262/ymf262.pdf)
requires at least 32 master clocks from address select to data, and another
32 clocks after data before the next address or data write; it specifies the
same rules for both register arrays. The
[Mega Mini manual](https://thezippsterzone.com/wp-content/uploads/2018/12/MEGAmini-manual.pdf)
documents virtual SCS slot 5, both port pairs and `$FF54` initial clear.
The Phase 9 experimental `tools/opl-paced-write.inc` selects slot 5 while
preserving other MPI bits, saves/restores CC and MPI, and provides the same
base two-LBRN delays previously measured. Its `OPL_PACING_EXTRA=1` assembly
option adds two further LBRNs to each gap for investigation; the default
reproduces the tested Phase 9 binaries exactly. The extra-delay variant has
only been assembled, not timed or tested on hardware. Reset is not performed
by the replay experiments; safe reset ownership and timing are untested.

The local MAME `coco_megamini_device::scs_write` forwards these port writes to
`ymf262`; `ymfm_opl.cpp` sets an internal busy-end timestamp on address/data
writes but those write paths still directly update address/register state and
do not reject an early write. Thus accepted MAME port writes do not prove
that real bus pacing is met. Prior MAME traces show 19 emulated CPU cycles
between select and data in this primitive. The actual Mega Mini oscillator,
chip and board setup/hold timings, physical slot contention and interrupt
routing remain unverified. The emulator does not implement the board's
extended programmable timer/IRQ routing. Do not use the hypothetical floor,
MAME acceptance, or either experimental cap as a hardware parity claim.

## Phase 10: independent timer and clock domains

The [Mega Mini manual](https://thezippsterzone.com/wp-content/uploads/2018/12/MEGAmini-manual.pdf)
documents a programmable board timer at virtual slot 16 and routes enabled
sources through the enhanced `/CART` interrupt system. It does not establish
an OS-9 ownership API or the actual timer clock, reload precision and full
acknowledgement semantics. The local Mega Mini MAME patch does not implement
that timer or enhanced interrupt routing. The board timer, the YMF262's two
timers, the GIME timer and EOU's 60 Hz VIRQ are separate resources; none may
be assumed exclusive to audio or freely substituted for the system clock.

The [YMF262 specification](https://scientific-solutions.com/surplus/parts/ymf262/ymf262.pdf)
uses a nominal 14.32 MHz master clock and specifies the 32-master-clock
gaps for both arrays. At nominal rates these are about 2.235 µs / 4 CoCo
CPU cycles per gap, but the actual device clock, bus timing, chip revision,
MPI switching and real electrical measurements remain unverified. The
software's tested address/data spacing of 19 emulated CPU cycles is not a
hardware measurement. No board-timer reconfiguration, global interrupt-vector
change, MAME-only fast path or production driver change was made in Phase 10.

## Phase 13: physical read and register-only scaffold

On a physical CoCo 3/Mega Mini, the user reported `FF7F=03 FF40=00 FF42=00`
immediately after fresh power-on and EOU boot, using the isolated `mmread`
probe. This is one post-boot read, not a board-reset, timer-frequency or
interrupt-routing validation. The Phase 13 MAME mask-only scaffold and its
514 host checks are described in [MEGAMINI-TIMER-INTERRUPT-ARCHITECTURE.md](MEGAMINI-TIMER-INTERRUPT-ARCHITECTURE.md).
The existing OPL MAME audit passed against both baseline and scaffold; timer
count/reload/acknowledgement and enhanced CART/FIRQ remain unimplemented and
physical parity for them is NOT TESTED. The scaffold is a separate patch and
was not promoted to the production MAME device.

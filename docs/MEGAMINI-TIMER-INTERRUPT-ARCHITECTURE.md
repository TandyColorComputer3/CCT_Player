# Mega Mini timer and enhanced CART/FIRQ — Phase 13

## Decision and physical baseline

**Timer emulation and EOU timer use remain unvalidated.** The available
[manufacturer manual](https://thezippsterzone.com/wp-content/uploads/2018/12/MEGAmini-manual.pdf)
identifies timer registers and interrupt masks, but does not specify the
board timer clock/divisor, count direction, load/reload sequence, read
semantics or acknowledgement. It is therefore not possible to implement a
correct countdown or assert/clear timing without inventing behavior. No board
timer, enhanced CART/FIRQ routing or EOU timer driver has been implemented.
Do not use this scaffold as an audio clock.

The user ran `mmread` on the **physical CoCo 3 and Mega Mini** immediately after
a fresh power-on and EOU boot and reported:

```text
FF7F=03 FF40=00 FF42=00
```

Under the manual's slot encoding, `$FF7F=$03` indicates SCS slot 4 and CTS
slot 1 at the instant sampled. `$FF40=$00` indicates the enhanced interrupt
mask was clear, and `$FF42=$00` has the enhanced IRQ-system enable and timer
enable bits clear. This is one **user-reported post-boot** observation; EOU
may already have written registers. It is not a measurement of the instant
of board reset, timer count, timer frequency, pending status, IRQ
acknowledgement, later activity or physical behavior under load. The `$00`
mask agrees with the scaffold's reset assumption in this one state; it does
not establish the actual hardware reset value.

## Specification and unknowns

All addresses below are gated through virtual SCS slot 16 (`$FF7F` low
nibble `$F`); OPL3 uses virtual slot 5 (`$4`). This table distinguishes the
manual's statements from behavior requiring further evidence.

| Register | Documented | Unknown or not established |
| --- | --- | --- |
| `$FF40` | Read/write IRQ control mask. Bits 0–3 select physical slots 1–4; bit 4 OPL3, bits 5–6 UARTs A/B, bit 7 board timer. | Reset mask; timing of masking; whether pending conditions latch independently of mask. |
| `$FF41` | Status bits identify the eight active interrupt sources. | Whether reading clears anything, masked-versus-raw semantics, edge/level/latch details and priority under simultaneous sources. |
| `$FF42` | Read/write extended features: bits 0–2 sound source, bit 6 timer enable, bit 7 enhanced IRQ forwarding enable. | Initial/reset behavior beyond the manual's stated legacy CART mode; timer enable transition behavior; reserved-bit effects and exact preservation rules. |
| `$FF43/$FF44` | Named timer MSB and LSB. | Input clock, divisor, counter direction, whether reads return latch or live count, write order, reload or compare semantics, zero/overflow behavior. |
| `$FF45` | Named timer reset. | Read/write direction, value semantics, whether it resets counter, pending IRQ, both, or has other effects. |

When enhanced IRQ forwarding is enabled, the manual says enabled sources can
assert `/CART` even when their physical slot is not selected for CTS. It
advises changing the CART interrupt vector. That advice is **not** evidence of
an EOU-safe driver interface, nor authorization to seize a system vector.
The timer inside YMF262 is separate from the board timer. UART A/B and other
physical slots share the enhanced mask/routing mechanism; interactions and
priority were not tested. The existing MAME OPL prototype forwards its chip
registers but does not implement the board timer, `$FF41` source status,
enhanced routing or the UARTs.

## Isolated MAME scaffold

`mame/phase13-irqmask-scaffold.patch` is a separate **register-only**
experiment against the previously patched MAME 0.289 source. It adds storage,
readback and save-state registration for `$FF40` in virtual slot 16. Its
reset-to-zero behavior is explicitly an **assumption**; the fresh-boot
physical observation above is consistent but does not prove it. The mask
currently has no interrupt-routing effect. `$FF41`, `$FF43–$FF45`, OPL-to-
CART routing and all timer behavior remain unimplemented. The original MAME
source, existing device patch and production player binaries were not changed.
This is not a completed timer model.

| Test | Status | Evidence and limitation |
| --- | --- | --- |
| Mask round-trip for all 256 byte values, feature-register independence and SCS isolation | PASS, MAME | 514 checks; `build/phase13/mask-audit/run.log`. Does not test real interrupt behavior. |
| Existing OPL/register/selector audit | PASS, MAME | 21 checks on baseline and scaffold independently; `build/phase13/opl-{base,candidate}/run.log`. |
| 6309 EOU boot, `/d1` directory and GShell desktop | PASS, MAME, both RAM sizes | `build/phase13/eou-{2m,512}/`; desktop display is not interactive GShell acceptance. |
| Read-only `mmread` and selector restoration | PASS, MAME 2 MiB | Verified module CRC `E5D1FB`; `bus.csv` shows `$33→$3F→$33`, with 26 emulated cycles between the two selector writes. This is not the entire masked interval or a real-hardware timing measurement. |
| `mmread` fresh-boot baseline | OBSERVED, physical, user report | `$03 / $00 / $00` as above; not a timer or IRQ behavior test. |
| Timer enable, count, reload, acknowledgement, reset | NOT RUN | No sufficiently specified timer model. |
| IRQ/FIRQ assertion/clear, slot and UART interactions | NOT RUN | Routing is not implemented in the scaffold. |
| Save-state restore, physical register write/readback, EOU interrupt probe, repeated lifecycle and forced termination | NOT RUN | No corresponding acceptance claim. |
| Interactive GShell, disk/independent-process progress during timer IRQ | NOT RUN | The timer IRQ does not exist in this model. |

The current 60 Hz measurements and physical-write lower bound are documented
in [OPL-TIMING-BENCHMARKS.md](OPL-TIMING-BENCHMARKS.md). Since no timer rate,
acknowledgement behavior or full IRQ cost has been measured, a timer-based
491-write or 1.5-second delivery rate cannot defensibly be calculated.
Hypothetical 120/240 Hz models remain estimates, not hardware results.

## EOU routing and ownership audit

The verified EOU KrnP1 (`9D89BE`) has a FIRQ vector path through `D.FIRQ`;
its initialization table includes `D.Crash` as the default extended FIRQ
handler. This is source/boot evidence, **not** a measurement of every live
vector after arbitrary drivers load. The actual EOU Clock (`972B38`) handles
VSYNC/VIRQ and uses shared GIME IRQ state; `F$IRQ` registers with the normal
IRQ polling system and `F$VIRQ` uses clock ticks. The manufacturer's proposed
CART/FIRQ vector change does not by itself establish a supported EOU driver
attachment, ownership arbitration, coexistence with the FDC, UARTs, keyboard,
mouse or graphics, or safe restoration. No FIRQ was injected into EOU and no
kernel/system-clock vector was changed in this phase.

The local MAME CoCo 3 routing connects the cartridge CART callback to PIA1
CB1; PIA1 interrupt outputs feed the CPU FIRQ merger. Other FIRQ sources may
share that path. The existing ordinary MPI implementation propagates CART from
the CTS-selected child and separately handles NMI/HALT; its virtual-slot and
Q-line behavior needs explicit regression coverage before implementing the
Mega Mini's enhanced aggregation. This code inspection does not prove the
physical board's electrical behavior.

## Next physical measurements

### Software-only alternative

A logic analyzer is useful but is not essential for an initial investigation.
On a dedicated fresh boot, an isolated diagnostic could first sample the
named timer bytes and IRQ status with the timer and enhanced IRQ forwarding
disabled, after checking that `$FF40=$00` and `$FF42` bits 6–7 are clear.
The manual does not specify whether timer or status reads have side effects,
so these would be exploratory reads, not a guaranteed noninvasive test; avoid
`$FF45`, whose access semantics are unknown. A constant result would not prove
that the timer is absent, stopped, or readable.

A separate, bounded follow-up could program one candidate timer value and
poll status with enhanced forwarding disabled, provided initial checks pass.
Compare observations at several programmed values and use OS ticks as a coarse
reference; return to the saved feature and selector values, and power-cycle
afterwards because the previous timer count and pending state cannot yet be
restored reliably. Polling may miss short pulses or observe a masked status,
and OS scheduling limits timing precision. No FIRQ ownership, acknowledgement
semantics, exact timer frequency, or audio deadline performance can be proven
by such a test alone.

The first exploratory sampler is `tools/megamini-timer-sample.asm`, packaged
as `build/phase13/mmtimer.dsk` (module CRC `9586F9`, SHA-256
`d49ebf19fb1a53ac96f271e0d9ecca2bca7fb27924a72e8efa94e4824f425de9`).
It checks the mask and feature bits before each sample, saves/restores FF7F
and CC, samples FF41/43/44 twice with an F$Sleep of 60 ticks, and never
accesses FF45 or writes the timer. Two sample lines and return to Shell were
observed in disposable EOU MAME with a standard MPI; screenshot:
`build/phase13/sample-tests/guest.png`. This establishes execution and output
flow, not Mega Mini semantics. The refusal branches and selector restoration
have been reviewed in source but were not separately observed in this run.
Board register reads may have unknown side effects, including acknowledgement
of pending status.

### Bounded timer-enable probe

`tools/megamini-timer-enable.asm` builds the separate `mmenable`
diagnostic (CRC `7DB10C`, SHA-256
`fa315da2ec9f4988372176af335157fd895c656f72a02a86d75f9782e72fea6b`).
The combined `build/phase13/mmtests.dsk` includes it and the unchanged
`mmtimer`; the original disk and production binaries remain untouched.
The enabled probe checks mask zero and feature bits 6/7 clear, saves selector
and feature, records a disabled sample, sets only timer-enable bit 6, takes
two samples separated by a fixed 256-iteration loop, restores feature,
selector and CC, and prints. It never writes timer load/reset registers or
enables enhanced forwarding. IRQ/FIRQ are masked for the bounded sampling
section; the actual 6309 masked cycle count has not been measured. There is
no OS call while enabled. Power loss, reset, or hardware failure during that
section cannot be handled by software; restoration of timer phase or pending
interrupts is not established. Reads of status and timer have unspecified
semantics and can have side effects.

Host-side synthetic 6809 instruction tests (`scripts/test-megamini-enable.cpp`)
passed 64 feature values, eight nonzero-mask and three feature-bit refusal
cases, plus an output-error path. To reproduce with the local CMOC usim:

```sh
lwasm --6309 --format=os9 --includedir=. -o build/phase13/mmenable tools/megamini-timer-enable.asm
src="$HOME/Documents/Coding/cmoc/src/usim-0.91-cmoc"
clang++ -std=c++17 -I"$src" scripts/test-megamini-enable.cpp \
  "$src/mc6809.o" "$src/mc6809in.o" "$src/usim.o" "$src/misc.o" \
  -o build/phase13/test-mmenable
build/phase13/test-mmenable build/phase13/mmenable
```

This test supplies invented register values purely to validate program logic;
it does not model physical hardware or measure cycles. The binary also ran
to Shell on disposable EOU MAME with a standard MPI, screenshot
`build/phase13/mmenable-eou.png`; that system did not emulate the Mega Mini.
The subsequent physical timer-enable observation is recorded below. IRQ
forwarding and timer-load programming remain NOT RUN. A changed count would be
evidence of a response, not a calibrated timer frequency; an unchanged count
is inconclusive.

#### Physical results reported by user

After the test above was prepared, the user reported three `mmtimer` runs
and one after a power cycle with `SEL=23`, `FEAT=00`, `IRQ=00`, and
timer reading zero. The mask field was not transcribed; no abort was
reported. The user described all `mmenable` results as zero, with no abort.
These are user-reported physical observations, not complete verbatim logs.
At `SEL=23`, SCS selected slot 4 and CTS selected slot 3 at sampling.
The no-abort result indicates the probe's preconditions passed at its checks,
subject to the correctness of the tested diagnostic and user report. Zero
readings do not distinguish a stopped or write-only counter, missing load,
unsupported readback, rapid wraparound, or other behavior. The enabled probe
did not load a period or enable CART forwarding, and an all-zero observation
cannot establish timer operation, frequency, or interrupt behavior. Do not
represent the synthetic simulator results as a physical hardware model.

The creator's [Mega Mini build article](https://thezippsterzone.com/2018/05/09/mega-mini-mpi/)
and its comments were reviewed. It identifies the XC95144XL CPLD and the
virtual-slot layout and directs readers to the linked manual. Neither article
nor comments specify timer clock, read, reload, or acknowledgement behavior.

### Controlled load and status polling

`tools/megamini-timer-load.asm` builds `mmload` (CRC `6B027D`,
SHA-256 `d6f60f7322c0a0f43ccbc3ac00d4c1a95689b04513a83973d9d6b0bb6084e07d`);
`build/phase13/mmload.dsk` also contains the unchanged `mmtimer`.
Each of three separately bounded trials checks FF40 zero and FF42 bits 6/7
clear, then reads status/MSB/LSB, writes FF43 followed by FF44 using $0100,
$1000, or $FFFF, reads again, sets only timer-enable bit 6, samples, polls
status 32 times and ORs those observations, samples again, and restores FF42,
FF7F and CC before printing. FF45 and the IRQ mask are never written; enhanced
forwarding remains off. There are no system calls in the masked interval.
The previous counter, reload or pending status cannot be restored; a power
cycle is needed after use. Status reads may acknowledge or otherwise alter
state. The write order, register read semantics and IRQ status mask behavior
are hypotheses, not validated behavior. A zero HIT does not prove no pulse
occurred. Precise interrupt-mask duration and timer frequency are unmeasured.

Host instruction tests with synthetic state passed 64 feature values, 11
refusal cases, ordered writes for all three values, and error cleanup:

```sh
lwasm --6309 --format=os9 --includedir=. -o build/phase13/mmload tools/megamini-timer-load.asm
src="$HOME/Documents/Coding/cmoc/src/usim-0.91-cmoc"
clang++ -std=c++17 -I"$src" scripts/test-megamini-load.cpp \
  "$src/mc6809.o" "$src/mc6809in.o" "$src/usim.o" "$src/misc.o" \
  -o build/phase13/test-mmload
build/phase13/test-mmload build/phase13/mmload
```

EOU MAME execution of the actual module on a **standard MPI**, which has no
Mega Mini virtual slot, stalled after printing the first two lines. The exact
cause was not established; accesses target other hardware in that setup.
A separately assembled version with the board registers replaced by private
RAM completed all three trials and returned to Shell; its screenshot is
`build/phase13/mmmock-eou.png`. The two versions are not identical binaries.
These tests do not establish that the actual module will complete on a real
Mega Mini, nor do they validate hardware behavior or cleanup after a fault.

#### Physical load-and-poll observation

The user provided a photograph of the physical CoCo screen after running
`mmtimer` and `mmload`. The diagnostic completed all three trials and
the screen subsequently showed a Shell prompt. Transcription:

```text
SEL=03 MASK=00 FEAT=00 IRQ=00 TIMER=FFFF
SEL=03 MASK=00 FEAT=00 IRQ=00 TIMER=FFFF
SET=0100 PRE=00/FFFF LOAD=00/0100 ON1=00/0100 ON2=00/0100 HIT=00
SET=1000 PRE=00/0100 LOAD=00/1000 ON1=00/1000 ON2=00/1000 HIT=00
SET=FFFF PRE=00/1000 LOAD=00/FFFF ON1=00/FFFF ON2=00/FFFF HIT=00
```

In these three trials the observed FF43/FF44 readback followed the written
values and stayed constant during the brief enabled sampling window; all
observed status bits remained clear. This supports register readback under the
tested access sequence, not a verified live counter or timer interrupt.
Unchanged readback could reflect a programmable latch, an inactive or
separately initialized counter, a counter not visible at these addresses, or
other behavior. Status could depend on the zero interrupt mask, and brief
pulses may not be observed. The photograph does not establish power-on state,
timer frequency, reload semantics, acknowledgement, forwarding, or correctness
under EOU load. Prior user-reported all-zero readings have different test
context and are not overwritten by this observation.

To establish behavior that software polling cannot resolve, obtain a fuller
board/FPGA specification or perform controlled physical observations with a
logic analyzer. Capture source clock, `$FF7F`, `$FF40–$FF45`, `/CART` and the relevant
bus strobes while varying one timer operation at a time. The test must first
establish read/write and reset/acknowledgement side effects, count direction,
clock frequency/divider, zero/overflow/reload behavior, enable transitions,
status semantics and `/CART` assertion/clear. Keep the enhanced IRQ-system
enable clear until the source and acknowledgement semantics are understood;
preserve the actual selector, feature and mask state, and treat restoration of
timer phase or pending events as **unproven**. Such a test has not been
performed. The existing `mmread` intentionally avoids all timer/status writes
and does not measure those semantics.

## Reproduction and identities

The original MAME source revision was `f34f02505e32c1993c6a782b6814232cbfc74e36`
with the existing `mame/megamini-mame0289.patch` and the Phase 4 read-only
cycle-counter patch applied. A disposable clone was used for the additional
`mame/phase13-irqmask-scaffold.patch` (SHA-256
`439e13a2ba5511d20cbc646ac4f6e3562bdd1a3c73c22fb6ca56ce34ee86a586`).
The tested scaffold binary SHA-256 was
`447d7f2b2cf92e52814df8f29d51b48362713c8143009756907473a44f390a41`; the
original OPL MAME binary was
`9c7156509154e7f0e0e04330a4db18d33ec6b6039d57d1ed43858cf884a8e543`.
Those temporary binaries were not retained across the host restart. The raw
logs and screenshots remain under ignored `build/phase13/`.

To rebuild, prepare a **disposable** MAME checkout at the pinned revision with
both existing patches applied and no `coco` binary, then run:

```sh
bash scripts/build-phase13-scaffold.sh /private/tmp/<disposable-mame> /private/tmp/<new-scaffold-binary>
PHASE13_MAME=/private/tmp/<new-scaffold-binary> \
PHASE13_ROMPATH='<local-rom-search-path>' \
PHASE13_OUTPUT="$PWD/build/phase13/<new-output>" \
  bash scripts/run-phase13-mask-audit.sh
```

The build script and audit runner were syntax-checked after the temporary
checkout disappeared; a rebuild with the new wrapper has **not** been rerun.
The original scaffold build and audit were actually run before that restart.
For private EOU media, `scripts/run-phase11-passive.sh` can repeat the boot,
directory and GShell-display check with `PHASE11_MAME` set to the isolated
scaffold binary and independent private 512 KiB/2 MiB lab copies. Never mount
the same writable VHD in two MAME instances.

The read-only probe source is `tools/megamini-readonly-probe.asm`; its OS-9
module `mmread` has CRC `E5D1FB` and SHA-256
`6be4279ade038c77644bde057c3b660ae6efedeb13fe28fd4b475a62f7135ea0`.
The private [test disk](../build/phase13/mmread.dsk) contains that module only.
It saves CC and the full MPI selector, briefly selects slot 16, reads the two
documented read/write registers, restores the selector and CC, then prints
in user state. It neither reads `$FF41/$FF43–$FF45` nor changes mask, feature,
timer, interrupt vectors or system clock. Its successful MAME bus trace is
`build/phase13/mmread-trace-2m/bus.csv`.

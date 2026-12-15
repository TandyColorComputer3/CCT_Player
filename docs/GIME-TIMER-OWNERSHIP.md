# GIME timer ownership in the tested EOU boot

## Decision and scope

**Do not use the GIME timer for audio yet.** The tested boot's `REL` initializes
it, the emulated timer runs and drives hardware text blink, and EOU shares the
GIME interrupt and video state. We did not find a documented allocation or
cooperative ownership interface in the EOU reference. We have **not** proved
that an existing module owns it exclusively, that no other module uses it, or
that a cooperative service is impossible. The current evidence is insufficient
to reprogram and restore it safely. In accordance with the Phase 11 gate, no
active timer probe, new IRQ registration, timer register write, vector change,
audio integration or production-binary change was performed. Consequently
probe jitter, full IRQ arrival-to-return cost, interference and restoration
are **NOT RUN**, rather than inferred from passive behavior.

The target is the existing private MAME 0.289 `coco3h` lab with 6309 EOU,
512 KiB and 2 MiB; it is not a physical CoCo or Mega Mini test. MAME's GIME
model and the actual hardware can differ, including 1986/1987 timer reload
semantics. Screenshots, traces and source extracts live only in ignored
`build/phase11/`.

## What was directly observed

| Evidence | 2 MiB | 512 KiB | Limits |
| --- | --- | --- | --- |
| Boot timer setup | REL at `$2606`, CRC `8E4840`, writes `$09` to `$FF94` and `$00` to `$FF95` at 6.677 s | Same bytes, PC, physical page and CRC | Observed `STU D,X`; `$2668` is the post-instruction PC, not the write instruction's start. The matching REL listing has CRC `8E4840`, setup table `$0900`, and `STU D,X` at offset `$0060`. |
| Post-boot timer and enable latches | 66 one-second samples: `$FF94:$FF95=09:00`, MAME's canonical timer value 2306; timer IRQ/FIRQ enable bits clear | Same | Sampled after boot from MAME saved fields, not guest register reads; no claim about transient enables between samples. |
| Timer activity | MAME blink state changes; frame-sampled intervals 0.134–0.150 s, median 0.150 s | Same | Sampled at frame boundaries, not a precision timer/jitter measurement. MAME's GIME implementation toggles blink on timer expiry and uses it for text attributes. Physical behavior was not measured. |
| Routine timer-register writes after the tap was attached at ~30 s | None observed to `$FF94/$FF95` or `$FF93`; no timer-source-bit changes on `$FF91` | Same | Positive control: 7,710 observed Clock-related `$FF92` writes, with maximum ~0.212 s between them. There is **no map-change notifier** in the successful capture, so address-map gaps and unobserved short-lived writes cannot be ruled out. `$FF91` task-only writes were intentionally filtered. |
| Disk and GShell | `/d1` directory displayed; GShell desktop appeared | Same | Shell disk read and GShell startup only; no keyboard/mouse navigation, further disk operations or application launch in GShell. |

The GIME's `$FF90` IRQ master-enable was set at sampled instants; `$FF92`
latch was `$09`, while its OS shadow `D.IRQER` was `$08`; `$FF93` was `$00`
and `$FF91` was normally `$00`, occasionally `$01` due to task selection.
The Clock source intentionally toggles CART enable around the shadow value.
The timer's `$20` bit was clear in the sampled IRQ/FIRQ enable latches, so
MAME would not route that timer as an IRQ/FIRQ at those instants. This is not
proof that the timer cannot be temporarily enabled by another component.

A boot trace's live physical page was saved on the host after the timer-write
callback, then the contained 298-byte `REL` was independently inspected with
ToolShed `os9 ident` (good CRC `8E4840`). The EOU `rel_beta6_6309.listing`
contained in the private VHD has the same module CRC and matching instruction
and table offsets. This is evidence of the **initializer**, not a lifetime
exclusive-owner declaration. The boot trace begins at 5 s; earlier firmware
writes and later remapping gaps are outside its proven coverage.

## Actual module/source matching

The passive observer inventories system-mapped modules at 40 and 95 emulated
seconds, reading the task-0 DAT mapping and checking module size/CRC. Both
configurations yielded:

| Component | Live size / CRC | Matched source evidence and findings |
| --- | --- | --- |
| KrnP1 | 3,805 / `9D89BE` | Previous directly verified active kernel; interrupt vectors switch task state and return through kernel paths. |
| KrnP2 | 3,188 / `CA0AEB` | Boot module and matching `krnp2_beta5.listing`. |
| Clock | 517 / `972B38` | Matching `clock.listing`; reads/acknowledges `$FF92`, merges `D.IRQS`, dispatches vertical-border tick/VIRQ and updates shared `$FF92` enable state. |
| Clock2 | 118 / `6CF198` | Matching `clock2_messemu_6309`; source `clock2_messemu.asm` reads emulator RTC ports `$FF50/$FF51`, with no direct `$FF94/$FF95` reference found. |
| VTIO | 2,952 / `156C70` | Matching `vtio_beta6.listing`; keyboard/mouse processing is connected through `D.AltIRQ` and tick-driven paths; no direct timer-register reference found by textual scan. |
| CoWin | 7,537 / `3C70C2` | Matching `cowin_beta6.listing`; no direct timer-register reference found by textual scan. |
| CoVDG | 3,463 / `2CC4E7` | Matching **`covdg_ver100.listing`**, not the older beta6 binary. It uses shared GIME video/control registers; no direct timer-register reference found by textual scan. |
| JoyDrv | 388 / `10DF89` | Matching `joydrv_joy_beta6.listing`; joystick sampling has timing loops; no direct timer-register reference found by textual scan. |

A critical provenance distinction: the *VHD root* `OS9Boot` contains a
DriveWire Clock2 CRC `D173CB`, whereas the actually mounted private boot
floppy's `OS9Boot` and both live captures use the MESS Clock2 CRC `6CF198`.
The actual boot and live module identities take precedence. Text searches for
symbolic or literal direct references do not detect every indexed/indirect
access and do not prove independence.

The `/dd/CMDS/GRFDRV` candidate has size 8,167, CRC `199209`, but the passive
system-map inventory did not establish the running graphics module's identity
or DAT placement. The private VHD's historical `grfdrv0724_1998.lzh` uses an
LH1 method unsupported by the available 7-Zip; its historical source was not
extracted or matched. A current NitrOS-9 GrfDrv source was consulted only as
an **unmatched reference**, not as proof about the active EOU binary. Thus
whether active graphics/GShell code directly or indirectly depends on the
existing timer reload remains unresolved. Similarly, disk drivers and every
possible loaded module have not been exhaustively audited.

## Interrupt and state relationships

```mermaid
flowchart TD
  REL["REL initializes GIME registers and shadows: timer $0900"] --> GIME["GIME timer: reload / input select"]
  GIME --> BLINK["GIME text blink phase"]
  GIME -->|"timer source, if enabled: $FF92/$FF93 bit 5"| LINES["GIME IRQ or FIRQ"]
  VSYNC["Vertical border"] -->|"IRQ enable bit 3"| LINES
  LINES -->|"IRQ"| ENTRY["Krn IRQ vector selects D.IRQ"]
  ENTRY --> CLOCK["Clock reads/acknowledges GIME IRQ status"]
  CLOCK -->|"D.XIRQ"| KRN["Krn context handling"]
  KRN -->|"D.SvcIRQ"| VIRQ["Clock: 60 Hz VIRQ countdown and IRQ poll"]
  VIRQ --> ALT["D.AltIRQ: VTIO keyboard/mouse/cursor work"]
  VIRQ --> OS["Registered device handlers and scheduler"]
  LINES -->|"FIRQ if separately configured"| FIRQ["FIRQ route: no audio ownership proven"]
```

This depicts confirmed initialization and OS IRQ relationships plus the
conditional documented timer route; no new timer IRQ route was exercised.
Reading `$FF92/$FF93` can acknowledge pending status. The observer reads the
MAME saved register fields rather than issuing guest bus reads. Safe sharing
would require a documented arbitration/ownership protocol for the timer reload
and its live countdown/phase, `$FF91` input select and task bit, `$FF90`
master enable, `$FF92/$FF93` enable and pending/acknowledgement state, EOU
shadows, any affected blink cadence, poll registration and every cooperating
user. Rewriting reload on exit would not necessarily restore elapsed phase,
missed interrupts or changes by another owner. No such protocol or documented
EOU timer-allocation interface has been established here.

The EOU technical reference documents `F$VIRQ` and the `/nil` VRN interface in
units of clock ticks; their observed source is 60 Hz VSYNC. These are supported
callbacks but not a demonstrated sub-tick scheduler. `F$IRQ` provides a polling
entry for a suitable IRQ source, not automatic permission to claim the shared
GIME timer. See the [EOU technical reference](https://www.lcurtisboyle.com/nitros9/EOUDOCS/NitrOS-9_EOU_Level_2_Technical_Reference_Manual.pdf)
and the [GIME register reference](https://www.6809.org.uk/twilight/sock/gime.html).

## Timing feasibility and alternatives

No authorized independent timer was established, so there are no measured
high-frequency timer callback costs or jitter. Previous Phase 10 replay is the
relevant measured baseline: the preloaded 1.5-second 1,308-write window had
maximum lateness 737 ms at 12 writes/60 Hz, 621 ms for the 14-write accounting
experiment, and 360 ms at 24. The observed 14-write busy IRQ vector-fetch to
post-RTI span peaked at 5,013 cycles without UI injection and 5,901 with the
attempted mouse inputs; both exclude interrupt recognition and initial CPU
stacking and include other OS activity. Full arrival-to-return cost and
interactive responsiveness remain **NOT RUN**.

`scripts/model-phase11-periodic.py` evaluates the exact locally supplied
`21_Inter` 1.5-second source window with preloaded events and explicitly
hypothetical 150-cycle first-data, 170-cycle event and 1,500-cycle
vector-to-resume base costs. It is an offline model, **not** MAME or a measured
GIME interrupt. For this one window, 60 Hz/14 and 120 Hz/7 give simulated
max lateness about 620 and 628 ms, while 120 Hz/14 gives about 304 ms and an
estimated 18.3% of elapsed cycles in the assumed IRQ model. The model omits
initial interrupt stacking, physical timing and contention, other work,
producer starvation and timer ownership. It cannot establish a safe or
achievable service frequency. Source events with the same timestamp must
still serialize at the chip; the Phase 10 optimistic 491-write chip-only
minimum was 2.192 ms at the assumed 14.31818 MHz chip clock, not a measured
board throughput.

Safest immediate alternative: retain the functioning existing 60 Hz player,
with documented dense-burst timing limits, and develop an offline,
CoCo-optimized timestamped event format with explicit fidelity/CPU tradeoffs.
Do not claim that compression alone resolves deadlines or producer starvation.
A separate hardware project could specify and independently emulate the Mega
Mini timer's clock, acknowledgement and shared `/CART` routing, then establish
EOU-compatible ownership and physical tests. Neither that board timer nor a
GIME timer is approved as an audio clock. A future shared GIME service would
need a system-wide owner/consumer contract and exact time, phase, blink and
interrupt preservation—not merely a save/restore of six bytes.

## Reproduction and capture limitations

With private writable, unmounted lab media and the Phase 4 cycle-observer
MAME binary, set `PHASE11_LAB` (containing `boot.dsk`, `eou.vhd`,
`tracks.vhd`), `PHASE11_DISK` (private RBF DSK), `PHASE11_OUTPUT` (new
absolute directory), `PHASE11_MAME`, `PHASE11_ROMPATH` and optionally
`PHASE11_RAMSIZE=512K`, then run `bash scripts/run-phase11-passive.sh`.
The runner copies the test floppy; boot/VHD inputs must themselves be private
and not mounted elsewhere. It types `DOS`, `dir /d1`, then `gshell` and captures
saved device fields, module identities and post-boot write taps. Analyze with
`python3 scripts/analyze-phase11-passive.py <output>`. To trace initialization
separately, additionally set `PHASE11_SCRIPT=mame/phase11-boot-timer.lua` and
analyze with `--boot`; this trace is intentionally short and outputs a private
physical page for writer verification. The sources and disk contents are not
committed. Run sequentially on the two private RAM-size labs.

The early exploratory `passive2-2m`, `passive3-2m`, `passive4-2m` and
`passive5-2m` runs exposed MAME/Lua tap/notifier lifetime problems: the host
diagnostic process segfaulted either at shutdown or during observer teardown.
Those runs and logs are preserved; they are **not** successful acceptance
runs. The final `boot3-{2m,512}` and `passive8-{2m,512}` runs completed without
that notifier, and their positive Clock writes bound only observable coverage,
not all possible blind spots. No guest timer state was modified by the observer;
the guest itself naturally writes normal OS hardware registers. A prior
`boot-2m` writer-scanning callback also crashed the diagnostic process; it
was replaced with the bounded page capture.

Observer SHA-256: passive Lua
`3216b33a8bbdb12bdfc0afa48a64b8eb9a4776bd6c522fa88eeaefbc36ad64a2`,
boot Lua `3d1733344b32049fc37fdaf13f8e18b9f8267c30222ad1d64f7fab541e30c832`.
These hashes identify the observers used for the final captures.

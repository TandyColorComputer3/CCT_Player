# Audio engine: current architecture and experimental direction

Status: **experimental research; not a reusable service or release**. The
user-visible objective is background audio while Shell, GShell, disk and other
processes continue. The current GShell failure means that objective is not yet
met for dense OPL tracks. See [diagnostics](OPL-SCHEDULER-DIAGNOSTICS.md),
[benchmarks](OPL-TIMING-BENCHMARKS.md) and [API proposal](AUDIO-SERVICE-API.md).

## Current pipeline

1. A foreground or background `cctopl` user process opens the song using
   OS-9 I/O, reads the header, seeks and loads command data into allocated
   8 KiB physical blocks. CCT/VGM/M3U paths use distinct loader/metadata
   routines. Normal I/O may block; GD3 metadata can cause additional reads.
2. The IRQ-streaming build asks the exclusive `/opls` path to allocate/map/
   clear/free owned blocks. Its producer maps input through F$MapBlk and
   restores mappings; the driver tracks each owned block and process mapping.
   Process-local U data holds parsing, state and song information. A 64 KiB
   logical process window remains the constraint; physical RAM is not flat.
3. The user process decodes register pairs and waits. It retains fractional
   44,100 Hz samples and converts to 50/60 Hz tick deadlines, emitting explicit
   end/no-op markers. Parser work and I$SetStt calls run in user context.
4. Each producer I$SetStt publishes a scalar timestamp/register/value and
   separate bank/marker into driver-owned system memory. The 240-record
   baseline ring has an exclusive owner; one IRQ-disabled publication section
   protects the copy/count. Full is backpressure; F$Sleep yields before retry.
   OPL parsing yields after 128 commands and retry sleeps one tick (EOU
   semantics), whereas PSG/GMC use their own values.
5. An F$VIRQ/F$IRQ service registered from driver system context increments
   a tick counter and services at most 12 or 16 entries per IRQ. For each OPL
   pair it saves CC and the live MPI register, selects virtual SCS slot 5,
   performs the banked address/data writes with bounded gaps, restores the
   slot and CC. It does not parse songs, allocate memory, print or perform
   disk I/O in IRQ context. Initial clear and the mute sequence are bounded
   hardware operations; measured maximum handler time must include terminal
   mute, not just normal notes.
6. Natural EOF sends a timed terminal and waits for driver completion. Stop,
   signal, parse error or underrun follows cleanup and mute paths; close and
   driver detach release owned maps, RAM and IRQ/VIRQ state. User-space
   callbacks and system calls may fail; full lifecycle correctness remains a
   test result, not guaranteed by this description.

The original legacy OPL player directly changes `$FFA9`, probes keyboard PIA,
uses busy timing and masks IRQ/FIRQ over playback. It remains a comparison
baseline and is not a multitasking architecture. Separate opt-in larger queues
are research only; the current tested 512-entry experiment still underruns on
GShell, and larger experiments did not demonstrate a usable start.

## Resource and scheduling boundaries

F$AllRAM/F$MapBlk/F$ClrBlk/F$DelRAM, I$Open/Read/Seek/GetStt/SetStt/Close,
F$Sleep, F$VIRQ and F$IRQ are explicit boundaries to instrument. Producer
preemption and shared-device latency can create gaps even after song data is
loaded. Ring occupancy alone does not reveal represented playback seconds;
the queue holds variable timestamps and large simultaneous bursts. IRQ budget
and handler wall time are independent of producer headroom.

The default driver saves/restores MPI selection for each pair, but it does not
provide a system-wide arbitration protocol against unrelated raw-register
clients. It owns its IOMan path exclusively, not every possible hardware user.
Shared PIA/clock/MPI ownership, real-device signal propagation, and physical
bus timing require independent proof. Do not infer safe cross-application audio
from path exclusivity alone.

## Development boundaries

A candidate can separate file/playlist policy, a reusable decoding library,
a timestamped event scheduler, and hardware-specific drivers. Keep any new
queue, batching or timing backend behind a distinct build and document its
memory and interrupt requirements. MAME, real hardware and host tooling are
separate evidence domains. No kernel change is justified by the current data.
See [cross-project integration](CROSS-PROJECT-INTEGRATION.md) for adoption gates.

## Phase 3: register pair experiment

An opt-in system-driver SetStat combines two same-deadline, ordinary OPL
writes in scalar registers and reports partial acceptance. It avoids passing a
process-memory pointer and preserves the legacy scalar call. Its two queue
publications each retain a short saved-CC critical section; it does not perform
F$Move or suppress IRQs over the pair. The isolated predecoded process uses the
interface; the actual streaming player does not. The six-second test can
nearly halve ideal transfer call count for its specific input, but GShell
still drains the queue, so this is not the replacement architecture or a
claim of measured producer CPU savings. See the Phase 3 matrix in
[diagnostics](OPL-SCHEDULER-DIAGNOSTICS.md).

A 16-event service remains bounded by a count rather than a verified cycle
deadline; it shortened the tested burst backlog while increasing observed
interrupt service time. Do not raise its cap or claim a safe real-time budget
until CPU cycles, terminal mute, device wait states, interrupt latency and
independent UI/disk workloads are measured on the intended systems.

## Phase 4 alternatives, ranked for investigation

The traced baseline combines a known avoidable backpressure race with a much
longer sleep/scheduling gap. A six-byte diagnostic that retries if the status
snapshot already shows space delivers ten more writes before failing; it is
not a usable architecture. The existing system driver uses 1,529 bytes static
storage and a 240 × five-byte ring within that storage; the baseline player
has 1,988 bytes of process data. These are observed module headers, not a
complete OS memory accounting. Estimates below are **incremental** and require
measurement; no IRQ budget is endorsed by them.

| Rank / option | Process and system memory estimate | IRQ and scheduling impact | Hardware compatibility / evidence |
| --- | --- | --- | --- |
| 1. F: hybrid parser, bounded transfer and timestamp service | At least one bounded producer staging buffer, e.g. 5N bytes for N five-byte records; existing 1,529-byte driver storage remains until a concrete design changes it | Separates parsing from publication, but still requires a proven wakeup and service budget; possible extra user process | Keeps bank ordering and conservative bus spacing; broadest design effort, not implemented |
| 2. C: deadline-aware producer wakeups | Small process-local timer/wakeup state; system timer resources not yet measured | May reduce full-queue sleeps; must prove no lost wakeups and cannot assume the scheduler will dispatch before a deadline | No direct chip timing change; system-state scheduling gap remains a risk |
| 3. B: OS-9-safe larger batches | At least 5N bytes staging plus bounded system-side scratch; exact task/DAT and memory size unverified | Fewer dispatches but bounded copy/publication and partial acceptance required; must measure max interrupt masking | No faster OPL writes required; F$Move can mask during a chunk and needs EOU-specific validation |
| 4. E: timestamp-aware bounded consumer | Additional counters/deadlines and perhaps a bounded event scratch area, exact bytes unknown | Can reduce dense-burst delay; measured max cycle and interrupt latency budget essential, including terminal mute | Must meet physical YMF262 write spacing and MPI arbitration; 16 writes already increased p95 IRQ time |
| 5. A: optimize scalar producer dispatch | No necessary new ring memory; exact code bytes depend on change | Measured pair call saves 1,478 cycles per two successful writes, but pair-only playback still starves; saved CPU alone cannot guarantee dispatch | Little chip-side risk if order and pacing unchanged; call path must remain OS-9-compliant |
| 6. D: small system-resident preparation | Additional system module/data (size unmeasured); may reduce user data | May bypass one scheduling gap but competes for system time; no parsing or blocking in IRQ and system-state monopolization risk | Hardware driver must remain bounded and ownership-safe; privileged design not yet justified |

This ranking is for the next measurements, not a commitment to implement all
six. A useful next test is an OS-9-compliant wakeup prototype plus bounded
batched publication, with a cycle-accounted independent workload and actual
GShell input. Do not conflate a callback with a dedicated audio thread or
assume a system-resident producer may access another process's mapping. Refer
to the [EOU Technical Reference](https://www.lcurtisboyle.com/nitros9/EOUDOCS/NitrOS-9_EOU_Level_2_Technical_Reference_Manual.pdf)
for process states and scheduling; the current trace is not sufficient to
claim a specific scheduler defect or that user-state priority cannot help any
other workload.

### Phase 5 update: eligibility is not dispatch

The matching live EOU Krn and KrnP2 listings now establish an actual timed
wake: the producer was inserted into the active queue after one clock tick,
then waited approximately 1.025–1.047 seconds before resuming. A separate
controlled run also delayed return from an already-published I$SetStt by about
one second. The opt-in deadline snapshot reduces one avoidable sleep race,
but neither a shorter yield nor an active-queue wake guarantees that the
user producer will run before its queued events expire. The experiment is not
promoted; see [scheduler diagnostics](OPL-SCHEDULER-DIAGNOSTICS.md#phase-5-wakeup-dispatch-and-deadline-aware-experiment-2026-11-11).

## Phase 6: event-block feasibility (experimental)

A host-only reference format stores exact 44,100 Hz sample timestamps and
ordered bank/register/value events. Each block is at most 240 bytes and begins
with an 18-byte header: two-byte magic, 32-bit sequence, 16-bit total byte
length, 16-bit event count, and a 64-bit absolute source-sample timestamp, all
big-endian. Groups carry a 16-bit sample delta and an 8-bit nonzero count;
each event is three bytes: bank, full register, value. A block ends before a
delta overflows or it runs out of room; identical timestamps may span groups or
blocks. Sequence increments modulo 2^32. Blocks can therefore be decoded
independently and retain source timestamps exactly. No CRC is in this format;
length, group bounds, bank, sequence and timestamp checks do not detect every
bit error. A host reference queue validates a whole block before accepting it,
returns the accepted prefix count with `ok`, `full` or `invalid`, and never
publishes a partial block. This is **not** an OS-9 queue or a concurrency proof.

All 796,382 writes in 23 private DOOM files round-tripped in order through the
host codec. Average storage was 3.563 bytes/write including headers and group
metadata, versus five bytes/write in the existing OPL ring. The host writes
only aggregate results to ignored build output, never music or decoded blocks
into Git. A 64-byte version of the format has substantially higher header
cost than the 240-byte version; neither is attached to the audio IRQ consumer.

Separately, `/bcp` is a non-audio SCF diagnostic driver with 64 bytes of system
scratch. From system process context it validates the supplied length,
16-bit range, user task and endpoint DAT entries before copying at most 64
bytes using EOU `F$Move` to system scratch. A user program checks all 64 bytes
and three error paths. No consumer can see scratch; there is no block queue,
format validation, sequence handling, partial acceptance, cancellation or
playback in this guest probe. It is **not** a secure general-purpose interface
or a production API. In particular, mutable caller data, task lifetime,
signal/close races and system-state interrupt assumptions need a full design.
No privileged call is issued by the user process and no guest MMU register is
written by our probe. The matching EOU kernel itself temporarily maps two DAT
slots inside its documented F$Move implementation.

The system-map snapshots and track-specific memory calculations are upper
bounds and workload examples, not an allocator reservation guarantee. Direct
system-resident double buffering must leave space for IOMan, GShell, other
modules, process descriptors and fragmentation. Physical RAM can be allocated
via system-context F$AllRAM and mapped with the documented calls, but an IRQ
consumer cannot safely assume another process's task map or perform arbitrary
blocking mapping/copy work. A production design would need explicit block
ownership, bounded transfer and a kernel-compliant way to access its data while
preserving map and CC on every exit. The 64 KiB logical map remains the limit
on both 512 KiB and 2 MiB machines.

### Memory budget under the sampled launch workload

These figures describe one private EOU boot, not a system-wide promise. At
first IRQ +3.10 s while launching GShell, the 240-record player and silent
process left 39 free system pages on both machines: the largest contiguous
zero-marker run was 38 pages (9,728 B) on 2 MiB and 39 pages (9,984 B) on
512 KiB. Free 8 KiB physical blocks were 206 and 14 respectively. The page
map and physical block map measure different constraints; see the allocator
failure in [diagnostics](OPL-SCHEDULER-DIAGNOSTICS.md#phase-6-system-memory-and-transport-feasibility-2026-11-11).

| Representation / requirement | Storage and measured status |
| --- | --- |
| Existing 240-record OPL ring | 1,200 bytes of queue records; driver static data is 1,529 bytes in total. It underruns the selected track on both tested RAM sizes. |
| Existing 1,024-record scalar experiment | 5,120 bytes of queue records; driver static data 5,451 bytes. EOU rejected that allocation on both tested boots before playback. |
| One corpus-peak 1.5 s grouped window, 240-byte blocks | 4,461 encoded bytes in 19 variable-length blocks, or 4,560 bytes as fixed slots; host codec only. |
| Two such fixed-slot windows | 9,120 bytes before metadata, ownership state, code and other reserves. This is near the sampled total and is not demonstrated safe or allocatable. |
| One corpus-peak 1.5 s window, 64-byte blocks | 6,081 encoded bytes in 97 variable blocks, or 6,208 fixed-slot bytes; the 64-byte guest probe copies opaque data and does not implement these blocks. |
| `11_I_SAW` entire grouped stream | 176,187 bytes, at least 22 physical 8 KiB blocks if stored separately. With the original player loaded, the 512 KiB snapshot had only 14 free physical blocks; the 2 MiB snapshot had 206. A full separately stored copy cannot fit in that 512 KiB snapshot. |

The full packed stream figure does not require a full raw-song duplicate in a
future streaming design. Storing both the entire 161,482-byte source file and
176,187-byte packed stream as separate 8 KiB allocations would require at
least 20 + 22 = 42 blocks, before other overhead. Smaller rolling buffers are
plausible from these figures but remain unvalidated. The user-level process
cannot map all physical RAM at once, and the existing IRQ consumer has no
proven safe mechanism to access arbitrary unmapped blocks.

## Phase 7: isolated rolling queue, not an audio candidate

`tools/rolling-block-driver.asm` and `tools/rolling-block-probe.asm` are a
separate SCF device and synthetic process. They do not replace or call the
player or audio driver. The driver has 323 bytes of static data, including
four fixed 64-byte slots (256 bytes); its OS-9 module is 781 bytes. A slot is
`E7`, a big-endian 16-bit sequence, an absolute big-endian 64-bit VGM sample
timestamp, a count from 1 through 17, and that many bank/register/value
triples. All triples in a slot have the same timestamp; another slot may have
the same timestamp. There is no padding interpretation. Fixed slots bound
copy and validation but can waste substantial space for sparse groups. The
host Phase 6 variable-length compression figures do **not** describe this
fixed-slot implementation.

One non-forked owner submits up to four whole slots. The driver validates the
range and its endpoint DAT entries, copies each slot from the user task with
system-context `F$Move` into the current unpublished tail, validates it,
then publishes it by changing tail/count with saved interrupt state. An IRQ
consumer reads only slots included in count. The synthetic consumer removes
at most one complete block per callback and verifies sequence, but makes no
sound. Close cancels the queue; a new open resets state. This is a
single-producer design: sharing the owner path with another process or
reentrant calls is outside the tested contract, and the enforcement of that
contract has not been proven. Cancellation after a copied but unpublished
slot, process death, memory-return and VIRQ teardown require further tests.
The empty/full count invariant explains why the IRQ cannot choose the tail
while its slot is being filled **under that contract**; the runs did not
observe an IRQ inside `F$Move`, and do not prove all interleavings.

The chosen small static area uses the normal IOMan driver allocation in system
context; no driver DAT-register writes or unowned physical blocks are used.
On the two clean test boots, opening this driver succeeded; its 323-byte data
request occupies at least two 256-byte pages. Actual allocator-call size,
placement, low-memory failure and return of those pages have not been traced
for this module. Phase 6 demonstrated that even ample free page markers do not
guarantee a large contiguous request succeeds across module-containing DAT
blocks. Explicit `F$AllRAM`/`F$DelRAM` ownership and mapped transfer outside
the system map are an architectural alternative, **not implemented or
validated here**, especially for interrupt-time access. No exact maximum safe
reservation for either memory size can be inferred.

This prototype provides at most 68 same-timestamp-grouped writes across four
slots; at 1,308 writes per 1.5 seconds that is at most about 78 ms of average
workload, and less with partially filled slots or bursts. It cannot survive
an approximately one-second producer gap by itself. Allocating 18 slots would
supply at most 306 writes, still less than the measured 1,308-write window;
4,461 bytes was the variable-length representation of that window, not a
sizing claim for fixed 64-byte slots. A larger capacity is not justified as a
fix without allocation, deadline and concurrency evidence.

**Decision: do not integrate or promote.** The isolated consumer is a queue
exercise, not an OPL timing service, and does not satisfy the consumer
acceptance gate. The next experiment should force IRQs at copy/publication
boundaries and validate abnormal owner teardown and allocation release; in
parallel, independently test a hardware-paced, bounded deadline-aware consumer
with a measured interrupt budget. Only then assess a safely owned, separately
mapped rolling store large enough for measured source horizons.

## Phase 8: isolated IRQ-boundary and OPL experiments

The queue and OPL experiments remain separate. A diagnostic copy of the Phase
7 queue driver deliberately executes a bounded delay **after** `F$Move` and
before validating/publishing the copied slot, with interrupts enabled. This
is an interleaving test only: it adds roughly a timer period of system-state
work and is unsuitable for a real driver. The original source and binaries
are not changed. On both memory configurations, the unchanged queue fixture
passed while 30 IRQs arrived in that widened window, five of which consumed
older published slots. Host analysis checked that each consumed slot differed
from the unpublished tail. This tests that particular window, including
wrap/partial acceptance as exercised by the fixture; it does not prove all
possible interleavings or an interrupt during the actual copy.

Separate open/dup/exit probes on both configurations observed: a second
independent open returns `E$DevBsy`; a duplicated path remains usable after
the original path closes; the final close allows a new open; and a process
that exits with `/roll` open/enabled is followed by a successful opener.
This is consistent with descriptor ownership and last-close cleanup, but is
not a general proof of refcounts or of forked/shared-producer exclusion.
The driver owns its static queue as part of the device data; the path owner is
a system path-descriptor pointer; the queue's IRQ/VIRQ registrations belong
to device initialization/termination, not to a single `I$Dup` handle. The
synthetic queue touches no audio hardware. Static-data return, module detach,
interrupt deregistration, asynchronously killed owners, low-memory errors,
adjacent-memory canaries and simultaneous producer calls remain untested.

A distinct `/ob` benchmark driver writes twelve alternating-bank synthetic
register pairs per 60 Hz virtual interrupt. It does not use the queue or parse
VGM, and it cannot schedule source deadlines. Its MAME GShell-startup run
completed and displayed the GShell desktop on 512 KiB and 2 MiB, but did not
exercise keyboard/mouse interaction, independent process progress or disk
work under load. It is a measurement tool, not a safe or promoted consumer.
No Phase 8 integration into CCTPlayer or the rolling queue was performed.

## Phase 9: bounded deadline replay remains experimental

Two new **independent, predecoded** diagnostics replay source OPL writes; neither
uses the rolling queue or production player. The burst diagnostic embeds the
491 simultaneous opening writes from a locally supplied `07_On_th.vgm`. The
window diagnostic embeds a 1.5-second `21_Inter.vgm` stream (1,308 writes),
with a one-byte due tick rounded upward to the next 60 Hz service. Each IRQ
services only due entries, in original order, and has a fixed cap of 12 or 24.
The source and generated assembly/binaries/media remain local in ignored
`build/phase9/` and must never be committed. They do not model producer
scheduling, disk, loops, cleanup of notes, or long tracks; timestamps are
quantized in the experiment. These are not production implementations.

All four combinations of 12/24 writes and 512 KiB/2 MiB produced exact
ordered source bytes for each fixture. Both limits still miss many dense source
deadlines. Doubling the cap roughly halves opening-burst delay but nearly
doubles measured service cost; a silent background process advanced in a short workload test, but GShell interaction
was not tested for this candidate. It must not be promoted on those results.
The baseline comparisons and complete qualification are in
[OPL-TIMING-BENCHMARKS.md](OPL-TIMING-BENCHMARKS.md).

The recommended next architecture is a **hybrid deadline-aware service**:
preprocess timestamped groups in a normal producer, publish safely owned
blocks in a properly mapped rolling store, and use OS-9-supported scheduled
service for bounded, paced bursts with an explicitly measured cycle budget.
A higher-resolution source could improve tick quantization only if its timer,
interrupt routing and ownership can be demonstrated to coexist with EOU and
other devices. Evidence in favor: the timestamped replay preserved order and
the larger bounded burst reduced lateness. Evidence against adoption: the
observed 24-write cost, no approved IRQ latency/fairness budget, one-second
producer scheduling gaps, insufficient queue horizon, incomplete queue
lifecycle proofs, and unverified physical timing. A documented compromise at
60 Hz would be to report and accept bounded late delivery for dense bursts;
it is not equivalent to original deadlines. No design is accepted yet.

## Phase 10: timing-source decision

**Decision: no acceptable independent timing mechanism identified yet.** The
60 Hz VIRQ source is owned by EOU and usable through `F$VIRQ`/`F$IRQ`, but it
cannot provide more than one callback per system tick. The separate Mega Mini
programmable timer and enhanced interrupt routing have no demonstrated safe
EOU ownership and are not implemented by the local MAME Mega Mini prototype.
The CoCo 3 GIME timer is emulated and is a plausible research candidate, not a
free resource: the actual EOU Clock shares GIME interrupt status and enable
state, and the timer is already configured in the sampled boot. Its use must
be negotiated with the system and other devices, preserve clock, display,
IRQ state and ownership, and be tested on real hardware. No global vector,
GIME timer register, board timer, kernel or clock was changed in Phase 10.

The isolated adaptive experiment precharges a fixed overhead and an estimated
per-event cycle cost, then processes only due events while accounting credit
remains. It is still driven at 60 Hz. The 3,000-cycle allowance is an
*accounting model*, not a hardware timer or a proven worst-case execution-time
bound; it permits up to 14 writes for this fixture. On both RAM sizes it
preserved 1,308 preloaded source writes and reduced maximum lateness from
737.029 to 620.977 ms, while increasing the maximum measured handler body from
1,980 to 2,429 cycles. That is measurable but does not establish deadline
adequacy, timer independence or system-wide fairness. A 24-write comparison
reduced maximum lateness further, to 360.168 ms, with a 3,876-cycle handler.
Neither policy is approved. All fixture traces are retained in ignored
`build/phase10/`; production and rolling-queue binaries remain unchanged.

Next investigate a cooperative GIME timer ownership protocol in a **separate**
non-audio probe, including the implications for GIME blink, timer state,
acknowledgement, `D.IRQS`/`D.IRQER`, `F$IRQ` registration, keyboard, video,
GShell, disk, existing drivers and exact restoration; verify the real board and
EOU source before any use. It may prove unsuitable. Only after an independently
owned finer timing source and complete arrival-to-return accounting are
validated should a bounded deadline consumer be replayed with the same source
and a functional foreground workload. The Mega Mini board timer requires its
own documented timer clock/reset behavior, compatible interrupt integration,
emulation and physical tests; it is not interchangeable with the chip's OPL
timers. Do not integrate the rolling queue yet.

## Phase 11: GIME ownership gate

The tested EOU boot's actual `REL` module, CRC `8E4840`, initializes the GIME
timer reload and EOU shadow to `$0900`. On both 512 KiB and 2 MiB, passive
MAME snapshots during Shell, a `/d1` directory read and GShell startup showed
the reload unchanged and timer IRQ/FIRQ enable bits clear at sampled instants;
MAME's timer and text-blink state continued running. This identifies the
initializer and a modeled video dependency, **not** a validated exclusive
owner, a complete list of later users or permission to replace its timing.
The actual live boot uses the MESS Clock2 CRC `6CF198`, not the DriveWire
Clock2 in the VHD-root bootfile. See [GIME-TIMER-OWNERSHIP.md](GIME-TIMER-OWNERSHIP.md)
for matched modules, trace limits, interrupt routing and the capture failure
history.

No safe cooperative timer interface, restoration contract or full graphics
and device dependency audit was established. The Phase 11 gate therefore
prohibited an active timer probe; no finer-frequency IRQ, restoration test or
full IRQ-cost measurement was run. Retain the current player and investigate
an offline optimized event representation with explicit fidelity/CPU limits.
An eventual Mega Mini timer or system-wide GIME service requires a separate
specification and independently verified ownership, coexistence, restoration
and physical evidence before it can become an audio timing source. No
experimental audio code was connected to the timer.

## Phase 12: host-only lossless format feasibility

The independent C12 v1 reference codec and full 23-track analysis are in
[COCO-OPTIMIZED-OPL-FORMAT.md](COCO-OPTIMIZED-OPL-FORMAT.md). Every original
write and 44.1 kHz timestamp, end time and loop position is preserved. The
2,163,701-byte corpus is smaller than both the VGM files and five-byte event
expansion, but still contains all 796,382 hardware writes. Source and
reconstructed streams produced bit-exact first-pass modeled YMF262 stereo for
all 23 tracks and one extra loop for all 21 looped tracks. This does not prove
physical parity or 6309 timing. No guest C12 decoder, queue integration,
allocation, interrupt budget or CPU measurement exists. The 491-write burst
and dense-window capacity limits therefore still apply; no new music format
has been promoted to the player.

## Phase 13: Mega Mini board timer gate

A fresh physical boot produced a reported mask/feature baseline of `$00/$00`;
this does not establish the board timer's clock, reload, acknowledgement or
EOU-safe FIRQ ownership. The manufacturer manual does not fully specify those
semantics. A separate MAME experiment implements only the documented `$FF40`
mask read/write storage; it does not route interrupts or model the board
timer. Hardware tests and a cooperative EOU interrupt contract remain open.
See [MEGAMINI-TIMER-INTERRUPT-ARCHITECTURE.md](MEGAMINI-TIMER-INTERRUPT-ARCHITECTURE.md).
No timer or scaffold has been integrated into the audio player.

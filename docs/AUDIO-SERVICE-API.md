# Proposed audio-service interface

Status: **design exploration only, not implemented or versioned for clients**.
The current `/opls` path is an experimental low-level, exclusive queue and
resource interface, not this proposed application API. The GShell failure and
measured timing misses are release blockers.

## Candidate contract

A future versioned service could accept requests to open a backend, play a
track, stop, and query state/capabilities/errors. Requests need a stable client
session/handle and a distinct operation ID, explicit ownership, bounded
messages, consistent asynchronous completion and cancellation semantics. A
client disappearing or receiving a fatal signal must not orphan audio, paths,
IRQ/VIRQ handlers, RAM or mappings. Define whether playback remains active
when the client exits; the first version should not silently infer ownership.

| Operation | Proposed semantics / unanswered condition |
| --- | --- |
| Play / change track | Queue a named resource with format and backend policy; explicit replacement behavior and completion/error signal. Path namespace and access permissions must be resolved in the originating process or service. |
| Stop | Idempotent graceful stop with a confirmed terminal state and mute; distinguish accepted from completed. |
| Pause/resume | Optional; only advertise when queue timestamps, chip state and ownership can be preserved correctly. |
| Query state / position | Snapshot with declared clock origin, resolution and latency; position must distinguish source time from audible execution time. |
| Volume | Optional capability; OPL FM voices do not provide a simple universal master-volume register. Never promise volume without a defined safe synthesis policy. |
| Seek | Optional; arbitrary FM register state requires deterministic reconstruction/checkpointing and must not be advertised until validated. |
| Errors and capabilities | Version/size-tagged records, backend ID, feature bits, maximum request lengths and documented numeric status. Return unsupported separately from temporary resource failure. |
| Ownership | Initially one active backend owner with explicit busy response; shared or mixed playback requires an independently designed arbitration/mixing policy. |

## Delivery options

An OS-9 driver/status-call interface keeps bounded hardware output and resource
ownership near IOMan, but status calls cannot assume user pointers are in the
system DAT image. Level II kernel F$Move is system-state-specific and its
source/task semantics and bounded copy/critical sections must be verified on
the actual EOU kernel before adopting a batched interface. A service process
can own file paths and decoding while clients use OS-9 IPC, but adds scheduling,
latency, failure recovery and process lifecycle questions. Either approach
requires explicit capability discovery and a compatibility/version scheme.
A hybrid is plausible: client library + producer/service process + small
hardware driver. No IPC primitive or status number is reserved by this draft.

Acceptance before standardizing: real EOU measurements under Shell, GShell,
disk and process pressure; ordered and timed OPL output; safe signal cleanup;
robust multiple-owner rejection; physical Mega Mini verification; and a
separate assessment for PSG/GMC and 6809. Do not introduce a kernel patch to
make the proposed API convenient.

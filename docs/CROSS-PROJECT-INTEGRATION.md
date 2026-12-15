# Cross-project audio integration

This is a proposed adoption plan, not an installed shared dependency. The
current `cctopl` engine and Mega Mini MAME device remain experimental, with a
reproduced GShell underrun and unvalidated physical timing. No other project
should treat the current module layout or private status codes as a stable API.

| Consumer | Initial integration needs | Gate before adoption |
| --- | --- | --- |
| DPaint EOU | Nonblocking start/stop and cleanup across graphics tools and window focus changes; no coupling to its drawing loop. | GShell/window, file I/O, and memory-pressure evidence with DPaint's real workload. |
| NitrOS-9 games | Small client, bounded latency, explicit ownership, predictable behavior on exit and game-specific CPU loads. | IRQ and CPU budgets measured with representative games; no raw-register conflicts. |
| Graphics demos | Reproducible start timing and multimedia synchronization; small optional dependency. | Quantified event timing and frame interference across graphics workloads. |
| GShell-launched apps | Service discovery, user-facing errors and client exit handling. | The currently reproducible GShell startup underrun must be resolved and tested cold/warm. |
| Future graphical player | Track metadata/playlist policy and UI in the app; only stable playback operations in the service. | Versioned interface, position semantics and supported formats validated. |

Proposed artifacts: a versioned client library for request formatting and
capability discovery; a producer/decoder or service process that owns songs,
paths, playlists and cancellation; a small hardware-specific driver for
bounded timed register output and hardware ownership; and host-side build,
MAME regression, trace analysis and physical-comparison tools. The client
library must fail cleanly if a compatible service or backend is unavailable.
Keep each source in one maintained package and publish versioned binaries and
headers only after the [API](AUDIO-SERVICE-API.md) and lifecycle gates are
proven. Do not copy the experimental engine into consumer repositories as an
implicit interface or add a graphical player as part of this work.

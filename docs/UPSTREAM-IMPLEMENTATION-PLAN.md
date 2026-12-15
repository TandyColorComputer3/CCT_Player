# CCT_Player 1.6 contribution plan

**Decision on December 14, 2026 — keep testing on the research branch.**
Todd's [original source](https://github.com/dragonbytes/CCT_Player/blob/44f9b519047c15defb7f549d28dd52e9b3acd8c5/cct_os9.asm)
has 3,128 lines. Through `2288d7e`, our [research source](../cct_os9.asm)
added 1,731 lines and removed 22, before counting the includes and drivers.
Preserve his parser, voice, attribution, labels and command line. Recreate
only the small changes below once the open tests pass. The [owner experiment](PLAYBACK-OWNER-PROBE.md)
is evidence for design decisions. Its launcher and temporary system mapping
are research code.

## Reading order and proposed commits

Each numbered row is a reviewable step. Start from a working build and
repeat the preceding checks after each step. Keep the existing playback path
working until the replacement can be tested end to end.

| Step and original labels | Smallest useful change and reason | Evidence and review check |
| --- | --- | --- |
| 1. `START_EXEC`, `VGM_LOADER_NEXT_BLOCK`, `CCT_LOADER_REQUEST_NEXT_BLOCK`, `VGM_GET_RAM_BLOCK` | Initialize per-track flags and loop state. Save the mapped base across reads, clear exactly that mapping, invalidate closed paths. Replace direct `$FFA9` writes at all three data loops with a shared OS-9 mapping helper so rescheduling preserves the bank. | [Loader failure](BASELINE.md#cocopsg-hardware-and-loader-diagnosis) and [CCT loop bug](PLAYLIST-STOP-TIMING.md#cct-end-command-anomaly-diagnosis-and-focused-fix). Test reads across 8 KiB, reserved `$E000`, short reads, failed allocation, EOF and replay. |
| 2. `VGM_WAIT_SAMPLES`, `VGM_SN76489_WAIT_SAMPLES`, `VGM_YM2149_WAIT_SAMPLES` | Share sample accumulation. Keep the exact fractional remainder and round only the next event deadline. Keep parsing and yielding in user state. | [Wait logic](../tools/psg-irq-scheduler.inc) and [clock limits](CLOCK-RELIABILITY.md). Check short waits, 735/882 samples, long rests, tick wrap, loop drift and disk stalls. |
| 3. `PLAY_VGM_DATA`, `PLAY_CHIP_YM2149`, `VGM_YM2149_CMD_CHIP` | Start with one supported chip. Queue timestamped writes. A small system driver owns blocks and path cleanup, registers IRQ/VIRQ, consumes bounded work and restores the live MPI and PSG control. Remove the song-long mask. | [Driver](../tools/psgstream.asm) and [PSG results](IRQ-PLAYER-HARDENING.md#final-measured-results). Verify reentrancy, CRC, data and system pages, counter, keyboard, mouse, Shell and VHD during playback. Force underrun and failed registration. |
| 4. `SIGNAL_HANDLER`, `EXIT_DEALLOCATE_RAM`, `EXIT_CHECK_PLAYLIST`, `EXIT_CLOSE_ALL_PATHS`, `EXIT_TO_OS9` | Use the supplied signal context to latch cancellation. Stop queuing, never advance on abort, drain on normal EOF only. Route failures through one cleanup path. Remove raw keyboard scans and input purge. | [Signal audit](STABILITY-ANALYSIS.md#ownership-and-signal-audit) and [cleanup tests](IRQ-PLAYER-HARDENING.md#failure-handling-and-ownership). Test BREAK, abort while loading, full queue, transition, forced death, repeated launch and exclusive ownership. |
| 5. `PLAY_CHIP_SN76489`, `VGM_SN76489_CMD_CHIP`, `SN76489_ALL_SOUND_OFF` | Feed GMC latch and data bytes in order through the same interface. Restore the live slot after every transaction. | [GMC traces](GMC-IRQ-INTEGRATION.md#live-mame-results). Compare every byte, retriggers, mute and disk access. Restore configurable slots before claiming parity. |
| 6. `DETECT_OPL_CHIP`, `PLAY_CHIP_OPL`, `VGM_CMD_CHIP_1`, `VGM_CMD_CHIP_2`, `OPL_ALL_SOUND_OFF` | Preserve both banks and retriggers. Bound probe, reset and address/data transactions, save CC and MPI, mute rhythm and all voices. | [Error 207 and timing](OPL-MEMORY-AND-TIMING.md). Both dense tracks completed under GShell on [stock EOU](OPL-STOCK-BOOT.md). [Fresh launches](OPL-STOCK-BOOT.md#fresh-launch-after-eof) passed in MAME. Verify physical restart, simultaneous-open errors and service lifetime. Verify [dense burst timing](OPL-DENSE-TIMING.md), interrupt latency, absent board, stereo and audible stop on hardware. |
| 7. `PARAMS_CHECK_SLOTS`, `LOAD_PLAYLIST_ENTRIES`, `EXIT_CHECK_PLAYLIST_FOUND` | Keep one `cctplay` command. Select only the required backend per song from the existing headers. Keep the command, options and playlist state independent of module placement. | [Packaging](PLAYBACK-OWNER-PROBE.md#packaging-and-lifetime). Require a cold mixed-chip M3U, repeat, failed transition and return to the first device under GShell. The probe selects a chip manually. |
| 8. `START_EXEC`, `PLAY_VGM_DATA`, `EXIT_CHECK_ABORT_FLAG` | Separate playback lifetime from terminal ownership. The worker alone opens audio. Stop signals that worker and waits. Finish suppresses further loops and playlist advance, releases the terminal and leaves cleanup to the worker. | [Detach and stop](PLAYBACK-OWNER-PROBE.md#packaging-and-lifetime). Single-file feasibility only. Test late requests, infinite loops, terminal closure, owner failure, normal exit and no further output or input consumption. |
| 9. `strPlayingFrozen`, `PRINT_LOADING_MSG`, `CALCULATE_SONG_LENGTH`, `EXIT_PRINT_COMPLETE_MSG` | **Wait for visual notes.** Replace the frozen message automatically on interactive runs. Read a consistent snapshot of serviced playback state and elapsed position, separate from queued work. Render the compact `-` to `=` bar outside IRQ. Keep background runs quiet. | [Current status interface](../tools/psgstream.asm) returns state and queue count. Position reporting and the quit prompt are **NOT RUN**. Check unknown duration, loops, redirected I/O, terminal restoration and both choices. |
| 10. Documentation and demonstration | Provide one build command and a short `MULTITASKING.md` walkthrough with a before/after diagram, register contracts, measured limits and an original small fixture. | Rebuild from a clean checkout. Follow a wait, write, stop and release without any research utilities. Repeat the [physical checklist](LESSONS-LEARNED.md#physical-coco-verification-still-open). |

**Example for Todd.** At `VGM_YM2149_WAIT_SAMPLES`, 400 samples leave
zero whole NTSC ticks and a remainder of 400. An intervening write is due
at tick 1. Another 335 samples complete exactly one 735-sample tick, so
the next write is also due at tick 1. Both writes keep their order. A full
callback defers excess writes to the next service. The clock cannot count
an interrupt the machine never serviced.

## Compatibility to preserve

| Original contract | Research evidence | Still required for one player |
| --- | --- | --- |
| CoCoPSG AY-3-8910 / YM2149, 1 or 2 MHz, selectable slot | Slot 2, single chip. VGM, CCT and same-device M3U [passed selected MAME tests](IRQ-PLAYER-HARDENING.md#failure-handling-and-ownership). | Other slots, clock/pitch accuracy, real cartridge and shared bus. Dual AY rejected. |
| GMC SN76489, selectable slot | Slot 1 VGM. [20,359 ordered bytes](GMC-IRQ-INTEGRATION.md#live-mame-results). Todd's CCT codes 1–3 contain no GMC code. | Other slots, physical clock, mute and mixed playlist. |
| Mega Mini MPI YM3812 / YMF262, virtual slot 5 | OPL2 and OPL3 VGM/CCT examples on patched MAME. [Earlier physical parity song](OPL-PARITY-SONG.md) used a different driver. | Physical stereo and timing, absent hardware, dense files and error 207. |
| VGM loops, CCT, header-detected M3U with automatic chip switching | Separate workers cover subsets. The [new probe](PLAYBACK-OWNER-PROBE.md) accepts one track with zero repeats. | Preserve default and explicit loops, infinite mode, mixed lists, malformed and large inputs, missing files and no-hardware errors. |
| Original CPU-specific wait paths and command options | HD6309 native, NTSC EOU Level II, 2 MB. One 512 KB emulated OPL smoke test. | No 6809 or PAL qualification. The experimental block transfer needs a 6309. Check all original CLI flags, help and errors. |

## Leave on the research branch

- Keep one tested implementation. Omit the comparison paths behind `LEGACY_LOADER_FIX`, `EXPERIMENTAL_PSG`, `CYCLE_BASELINE`, `CLOCK_SCHEDULER`, `CLOCK_PARK_LONG`, `IRQ_STREAM`, `GMC_IRQ` and `OPL_IRQ`. Preserve necessary behavior. Explain any remaining CPU, timing or hardware build choices.
- Exclude `LOADER_TRACE`, `TIMING_TRACE`, `OPL_TRACE`, `OPL_*DIAG`, `OPL_*PROBE*`, `OPL_QUEUE_*`, `OPL_BLOCK_RING`, `OPL_TWO_BLOCKS`, `OPL_MEASURED_NTSC`, `OPL_PRIME`, `OPL_READ_CACHE`, `OPL_ASSIST`, `OPL_PAGED`, `OPL_LOW`, `OPL_DENSE`, `OPL_REPEAT`, the temporary service, fault injection (`IRQ_FAIL_*`), priority trials, driver variants and the `ownerprobe` launcher.
- No clockpack, resident preload, external stop utility, host conversion, private media, emulator patch, allocator taps or test scripts as runtime dependencies. Keep SoundLab experiments and the graphical 320×200, 16-color CoCoAmp separate.

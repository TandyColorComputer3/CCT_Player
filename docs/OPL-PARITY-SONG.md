# OPL3 musical parity fixture

## Longer, louder comparison

After the user reported insufficient physical listening volume, the generator
gained explicit carrier attenuation and repetition options. Its default output
remains the earlier short fixture. The new private disk
`build/opl-louder/music.dsk` contains `medium.vgm` and `loud.vgm`, both 65.5
seconds, with carrier attenuation 12 and 0 respectively (earlier value 28).
These are programmed increases of 12 and 21 dB, preserving modulator settings
and timbre. Generate with `--carrier-level 12 --repeats 8` or
`--carrier-level 0 --repeats 8`. Outputs are never overwritten by the generator.

Both songs completed under the rebuilt Mega Mini MAME, matching all 899
source writes in order. Captured stereo PCM peaks were 2,889 and 8,171
respectively, with no samples at the 16-bit clipping rails; RMS levels were
1,172.5 and 3,317.0. Maximum relative event lateness was 83.8 ms in both;
ordered completion does not imply exact timing. Physical volume and analog
clipping have not been tested. Logs, WAVs, bus traces and final screens are
under `build/opl-louder/{medium,loud}-run/`, with stereo extracts alongside.
The final loud-run screenshot shows return to Shell. These are generated
musical variations, not copyrighted source songs or a human listening result.

Mount the new disk and run `/h1/cctopl -l 0 /h1/medium.vgm`, then
`/h1/cctopl -l 0 /h1/loud.vgm`, substituting the actual disk device. Reduce
the mixer setting before trying the louder versions. Use the same files on
MAME and physical hardware for a meaningful comparison.

`scripts/make-opl-parity-song.py` generates an original 17.5-second VGM:
one second of quiet setup, eight two-second phrases and a half-second
release. The lead alternates between bank 0/left and bank 1/right each
phrase; a quieter centered accompaniment uses bank 0. It contains 251 OPL
writes, including 143 in bank 0 and 108 in bank 1. OPL3 stereo requires
listening to the board's stereo output, not its mono cartridge audio.

The private output `build/opl-parity-song-v2.vgm` has SHA-256
`f9f131740e7338fabaf3f2c105b8be65a4c5f97d11818359bc0c8940daf20ca4`.
The separate `build/opl-parity-song.dsk` contains those exact bytes as
`parity.vgm`, and existing standalone `cctopl` and `cctstop` binaries.
It was never mounted in an emulator during staging.

The existing VGM parser and independent C12 round trip preserved the 251
ordered writes, both banks and sample duration. The preexisting MAME ymfm
host renderer produced nonzero stereo PCM: 820,297 nonzero frames at 49,715
Hz, peak absolute sample 1,444. This does not prove audio is audible or
balanced on speakers, real-hardware behavior or physical/MAME equivalence.

## Mega Mini MAME playback

The pinned MAME 0.289 source revision
`f34f02505e32c1993c6a782b6814232cbfc74e36` was built with the existing
`mame/megamini-mame0289.patch`. The ignored executable is
`build/mame-0289-parity/coco`, SHA-256
`66658649e65ff485462a11deb30ed1ec11c8f2c1a5ac2a78c8e9bb7bc5bdb024`.
`build/opl-parity-ready.dsk` is a separate copy of the test disk with
`clockpack` added; no earlier disk or player binary was replaced.

The guest command `/d1/cctopl -l 0 /d1/parity.vgm` ran after
`load /d1/clockpack` on private EOU boot and disk copies. The bus trace
matched all 251 source register writes in order, across both banks; the
screenshot `build/parity-mame-run/final.png` shows return to Shell.
Relative to the first matched write, the source's first-to-last write span
was 17.000 seconds and the output span was 17.021906 seconds. Worst relative
lateness was 33.77 ms, p95 20.94 ms, and median 11.85 ms. These are guest
trace measurements, not physical timing or proof of exact source deadlines.
The multichannel WAV had nonzero left and right OPL signals; consecutive
two-second lead phrases alternated the louder side. The extracted stereo
recording is `build/parity-mame-run/song-stereo.wav`. The automated run did
not establish human listening or physical playback comparison.

The user subsequently reported that the song sounded identical by ear on the
physical CoCo and MAME and worked in foreground and background. In a further
background run, starting GShell after the music began resulted in error 207,
reported as process memory full, while music continued. The report does not
identify which machine produced that GShell error; neither the failing
allocator call nor its memory state was captured. It does not establish a
full GShell multitasking pass or a cause for the allocation failure.

The user clarified that error 207 occurred on the physical 2 MiB CoCo.
An isolated 2 MiB MAME comparison with the rebuilt Mega Mini device and
private copies did not reproduce it. In one player run and one repeated run,
GShell was launched about one second after the first musical key-on; each
displayed the desktop and delivered all 251 source writes in order. A third
run omitted `load /d1/clockpack` and produced the same result, establishing
that this particular standalone player and fixture did not require that
preload in these runs. GShell interactivity and physical no-clock playback
were not checked.

At the pre-GShell snapshots the clean control and clock-only control had
51 free system pages (256 bytes), with 232 and 231 free 8 KiB physical blocks
respectively. During player playback the pre-GShell snapshot had 42 system
pages and 227 physical blocks with clockpack; without it, 42 and 228. These
are workload-specific snapshots, not exact module sizes or proof of causal
allocation costs. The live kernel identity `9D89BE` and allocator hook bytes
were verified; no hooked F$SRqMem return carried an error in the three initial
MAME conditions. Other allocation paths and the physical machine were not
observed. Capture source: `mame/opl-parity-gshell-memory.lua`; raw data and
screenshots are in ignored `build/parity-gshell-{control,clock,player,player-repeat,player-no-clock}/`.

The user further identified the triggering physical sequence: after a
foreground run completes, a second background run followed by GShell
produces error 207, but a background run followed by GShell after a clean
boot works. Two additional 2 MiB MAME runs reproduced that order, one with
clockpack and one without. GShell's process and desktop appeared in both,
and the second playback matched all 251 ordered writes; no hooked F$SRqMem
return carried an error. Before the foreground run and after it completed,
snapshots showed 51 free system pages and 231 free 8 KiB physical blocks
with clockpack, or 51 and 232 without. These coarse maps do not prove complete
resource cleanup, rule out fragmentation or detect every other allocation
failure. This does not reproduce or explain the physical error. The captures
are `build/parity-gshell-repeat/` and `build/parity-gshell-repeat-no-clock/`;
no physical process-map or allocation trace was collected.

### Extended lifecycle follow-up

After confirmation that both physical sequences omitted clockpack, an
additional 2 MiB Mega Mini MAME test performed seven foreground completions,
then an eighth background run followed by GShell one second after key-on.
The observer now records all 256 system-page markers, all physical-block
markers and all eight system DAT entries, rather than comparing totals alone.
Each of the seven post-foreground snapshots matched the pre-playback values
byte-for-byte in all three arrays. Each had 51 free system pages and 232 free
physical blocks; the largest free system-page run was 44. There were no
errors at the verified F$SRqMem return hook. GShell's process and desktop
appeared on the final run and all 251 final song writes matched in order.
Interactive GShell acceptance is not established by its desktop screenshot.
Evidence: `build/parity-gshell-lifecycle8/` (maps, memory, allocator, bus and log).
This excludes a cumulative change in those allocator maps at the sampled
idle points in this MAME boot, not a physical resource leak or every possible
retained resource. The physical before/after reports remain unavailable.

Source review identified a diagnostic gap: `PSG_CLOCK_CLOSE` preserves caller
CC and D, hiding an I$Close failure from its caller; other cleanup paths also
perform best-effort release without preserving every failure. The driver's
Close calls Stop and ReleaseMemory before clearing Owner, and Term removes
VIRQ/IRQ registrations when detached. These source paths describe intent;
they do not prove that every physical cleanup call succeeds. No production
binary was changed based on this unconfirmed hypothesis. Prior physical
CoCoSDC evidence used different disk-driver and system DAT placement from
the current EmuDsk MAME boot, so reproducing its memory layout requires the
physical reports or corresponding boot media.

### Physical before/after diagnostic

#### Returned physical reports and revised failure boundary

The user returned the modified diagnostic disk and clarified that GShell
opens while music continues, but Calendar/Calculator launched from its Tandy
menu report error 207. A preserved copy is
`build/physical-memory-20261121/returned.dsk`, SHA-256
`61d273b2a97064573a52f282503416ba1592c1b49191fc8ace349b05b171db34`.
Its player SHA-256 equals the tested standalone player
`81c61232dee8beef05c8b91bee4783743abdf17d8e664e2c0b4d8a97e289fa04`.
Raw reports, normalized text and `report.diff` are saved alongside it.

Both physical reports completed all four sections successfully. Physical free
RAM was 229 blocks (1,832 KiB) both times. All listed process DAT mappings,
including SYSTEM `00 .. 05 01 02 03 04 3F`, were unchanged; neither report
contained cctopl, OPLStream, opls, CCTClock or ctclock in its module directory.
The same six process IDs/primary programs were present (SYSTEM, three Shells,
the observer and its child); transient ages and stacks differed. This does
not measure the system-page bitmap or state during a failed widget launch.

Module use-count deltas were RBF +12, RBSuper +12, DD +4, H1 +8, SCF +1.
The earlier MAME before/after music reports had matching aggregate deltas:
RBF +12, DD +4, EmuDsk +4, D1 +8, rb1773 +8, SCF +1. A new private MAME
snapshot-only control (no song between reports) produced RBF +8, DD +4,
EmuDsk +4, D1 +4, rb1773 +4. Thus report collection contributes to use-count
changes; the additional playback-associated deltas match across physical
and emulated systems. These counters alone do not establish either a leak
or correctness of device lifecycle. The control is preserved under
`build/mstate-control-20261121/`; `MSTATE_CONTROL=1` selects it in the guest
capture script. No physical widget-failure allocation has yet been traced.

In the host EOU image, GShell's strings identify `gcalc` and `gcal` as menu
programs; their module sizes are 12,923 and 6,678 bytes (GCal also contains
a Rename module). This identifies an additional program launch beyond the
desktop, not its failing OS call on the physical system. Prior desktop-only
MAME tests cannot be counted as widget acceptance. Next controls must compare
widget launch on a clean boot without audio, during background playback,
and after playback finishes, before selecting an implementation change.

`tools/opl-memory-snapshot.asm` builds `mstate`, a user-state wrapper
around EOU's `mfree`, `pmap`, `procs -e`, and `mdir -e`. Its output can
be redirected to a guest file. It makes no direct system-map, timer or
interrupt changes. The diagnostic and its child programs consume memory and
may load modules; their effect can change the very scenario being observed.
`mfree` describes physical blocks; `pmap` shows DAT mappings, not 256-byte
system-page availability; module directory and process reports are
snapshots, not proof of complete resource ownership or cleanup.

The private `build/opl-memory-diagnostic-v2.dsk` combines the unchanged
parity fixture/player with `mstate` (module CRC `408B94`, SHA-256
`b4b7fb643d0d55a238538efcd3ce7fa3ba9f0a57344002dff0cce72bc68d81f5`).
Disk SHA-256
`0ad9c7e6bc43e476109cdba66754e7edfa832a452a2d9cb71b709faed8a6a825`.
In the 2 MiB private Mega Mini MAME boot, redirected before/after reports
completed around foreground playback without clockpack; both included all
four command sections, four zero child statuses and `MSTATE: COMPLETE`.
The records and final screenshot are in `build/mstate-eou-test-v2/`;
the automated guest script is `mame/opl-mstate-capture.lua`. This does not
prove that the physical error can be reproduced with the diagnostic present.

The automated run uses `mame/opl-parity-song-capture.lua` and preserves
`build/parity-mame-run/bus.csv`, `output.wav`, screenshot and run log.
An interactive launch with independent working copies is:

```sh
bash scripts/run-opl-parity-mame.sh
```

At BASIC enter `DOS`, then `load /d1/clockpack`, followed by
`/d1/cctopl -l 0 /d1/parity.vgm`. The launcher uses private persistent
copies under `build/opl-parity-demo` and the local ROM search path; stop
MAME before mounting those writable copies elsewhere. The launcher was
syntax checked but has not been run interactively in this environment.

To regenerate without overwriting an existing file:

```sh
python3 scripts/make-opl-parity-song.py build/new-parity.vgm
python3 scripts/analyze-phase12-corpus.py build/new-parity.vgm --out build/new-parity-analysis
python3 scripts/run-phase12-audio.py build/new-parity.vgm \
  --c12-dir build/new-parity-analysis --renderer build/phase12/ymfm-compare
```

Mount the test disk on the physical system and the Mega Mini-enabled MAME
system separately, never concurrently as a writable image. If mounted at
`/d1`, first run `load /d1/clockpack`, then
`/d1/cctopl -l 0 /d1/parity.vgm`; use the correct device name if mounted
elsewhere. `/d1/cctopl -l 0 /d1/parity.vgm &` starts it
in the background and `/d1/cctstop` requests a stop. Listen at matched
volume, through comparable stereo outputs, for pitch, melody, tempo, lead
movement, tone, envelope and note cutoffs. A successful host render is not a
claim the resulting melody has been human-auditioned.

# MAME Mega Mini OPL3 audio prototype

This is a partial Mega Mini device for upstream MAME 0.289, commit
`f34f02505e32c1993c6a782b6814232cbfc74e36`. The separate `megamini`
cartridge extends MAME's existing four-slot MPI and uses its YMF262 core.
The ordinary `multi` device is still available. The work is based on the
[Mega Mini manual](https://thezippsterzone.com/wp-content/uploads/2018/12/MEGAmini-manual.pdf)
and MAME's existing MPI code, which retains its upstream BSD attribution.

Implemented: full-byte `$FF7F` readback and SCS selection, physical SCS slots
1–4, OPL virtual SCS slot 5, status read at `$FF50`, writes at `$FF50`–`$FF53`,
and reset on read or write at `$FF54`. `$FF42` in virtual slot 16 stores and
returns the extended register; it does **not** implement the analog switch or
interrupt features. The OPL outputs feed dedicated left/right MAME speakers,
representing the always-available stereo jack. The 14,318,181 Hz clock is an
assumption consistent with the player documentation; verify against hardware.

Limitations: CTS/CART behavior is inherited from the ordinary MPI and only
uses the lower two bits of the CTS selector, so virtual CTS selections are not
faithful. Physical slot audio is handled by existing MAME cartridge devices,
not the Mega Mini analog switch. UARTs, programmable board timer, enhanced
interrupts, IRQ propagation from OPL and exact reset/electrical timing are not
implemented. The placement and gain of OPL channels are provisional; the
independent speakers may produce multichannel WAV files. No claim of accurate
hardware emulation or production readiness is made.

## Build and run

Obtain a clean checkout of the pinned MAME commit and run:

```sh
bash scripts/build-mame-opl.sh /path/to/mame
MAME_BIN=/path/to/mame/coco bash scripts/run-mame.sh opl
```

The build requires MAME's normal build prerequisites and may take substantial
time and disk space. The script verifies the commit, checks/applies the patch,
and builds a separate CoCo-focused binary. It never replaces Ample's MAME.
The `opl` launch uses the project's writable media and requires the same ROMs
as the existing modes. Because this reduced build omits the parent machine
from its driver list, MAME may require the CoCo 3 ROM under the `coco3h` ROM
set rather than resolving it through `coco3`; use a private local ROM path if
necessary. Do not commit ROMs or media. Set `MAME_ROMPATH` when needed.
The launcher retains its existing protection against launching on open media.

Rollback: use the unmodified Ample binary and `base`, `psg`, or `gmc` mode;
in a patched source checkout, `git apply -R /path/to/megamini-mame0289.patch`
reverts the changes after verifying no conflicting edits.

## Evidence and limits

- **PASS:** CoCo-only build on macOS, upstream MAME 0.289, including the patch.
- **PASS:** Headless Lua bus test enabled GIME SCS, selected `$34`, read initial
  status `$00`, started the OPL timer and observed `$C0`, reset it and observed
  `$00`, read back extended register `$04`, and restored `$33`. The script is
  `mame/smoke.lua`. It performs host-injected bus accesses, not a guest program.
- **PASS:** `mame/tone.lua` generated a 48 kHz WAV with nonzero signal in each
  dedicated OPL speaker channel. Human listening, pitch, stereo placement,
  bank 1, duration, and fidelity are **NOT RUN**. A host-generated tone is not
  evidence of player or operating-system behavior.
- Initial smoke test did not cover EOU or player execution. The later EOU
  results and remaining gaps are recorded below.

For a headless smoke run, use a local legal ROM path and a MAME binary built as
above. `SDL_VIDEODRIVER=dummy` is appropriate on the tested macOS host:

```sh
SDL_VIDEODRIVER=dummy /path/to/mame/coco coco3h \
  -ext megamini -ext:megamini:slot4 fdc -rompath "$MAME_ROMPATH" \
  -video none -sound none -skip_gameinfo -autoboot_script mame/smoke.lua \
  -autoboot_delay 0 -seconds_to_run 3
```

This diagnostic changes GIME and MPI registers on a disposable bare machine; do
not attach writable EOU media. The tone script may similarly be run with
`-wavwrite /private/tmp/megamini-tone.wav` and no mounted disks.

## EOU, detection and two-bank run (2026-11-10)

A second run used the patched CoCo-only MAME executable, `coco3h`, HD6309,
2 MB, the existing 63EMU helper, and private copies of the EOU VHD and both
floppies. No canonical media was mounted. The generated RBF test floppy held
the upstream `cctplay`, `clockpack`, `cctopl-standalone`, and the project's
generated OPL test fixtures. See the ignored local
`build/megamini-eou-evidence/` directory for the run log, bus CSV, WAV and
screenshots; these artifacts are not committed.

| Check | Status | Observed evidence |
| --- | --- | --- |
| EOU boot | PASS | Shell+ appeared after `DOS`; screenshot `dir.png`. |
| Floppy access | PASS | `dir /d1` listed the staged files before and after playback; screenshot `end.png`. Both players also opened the staged VGM headers. This does not test physical CoCoSDC or DriveWire. |
| Original player's detection | PASS | Unmodified `cctplay` selected `$34`, reset `$FF54`, read timer status `$00` then `$C0`, and restored `$33`. Its screen identified YMF262 and Mega Mini (`original.png`). |
| Original player's file completion | FAIL | With the tiny `opl3.vgm` fixture, the original player displayed error `$C9` and aborted after identification. No claim of original-player playback is made. |
| IRQ player, bank 0 | PASS for emulated output | `cctopl` wrote bank-0 `$B0=$31` at 93.9214 s and `$B0=$11` at 95.9219 s. OPL speaker WAV channels 3 and 4 had RMS about 360 during the note and zero at 97 s. |
| IRQ player, bank 1 | PASS for emulated output | `cctopl` enabled OPL3 mode and wrote bank-1 `$B0=$31` at 113.8969 s and `$B0=$11` at 115.8977 s. Both OPL speaker channels had RMS about 360 during the note and zero at 117 s. |
| Human listening, pitch, fidelity, physical comparison | NOT RUN | Nonzero PCM and key-off do not establish audibility or hardware accuracy. |

The bank fixtures hold a note for two seconds, followed by release. The bus
observer was installed after the machine booted; it records all CPU accesses
at those addresses, including unrelated floppy accesses, so filter OPL writes
by the low nibble of the latest `$FF7F` write. The WAV has five channels in
this configuration; channels 3 and 4 (zero-based) are the added OPL speakers.
The foreground IRQ-player commands returned to Shell; these tests do not prove
interactive responsiveness during playback, leak freedom, or full acceptance.

Input SHA-256: original `cctplay`
`eabe6b6f3910ebd1af557f64b02c1fb1e1802a3a07a1bf134016b1a4a6792f36`;
`cctopl-standalone`
`f26973dcd6a612bfcb3bcbb73434da2e3cbdd32b1cb19b61216ddd5ebfbc8068`;
`opl3-sustain-tone.vgm`
`bea0871f8594ba39a7b4845babc0738e44fd75b6a6831b0566df9925386b78ad`;
`opl3-bank1-sustain-tone.vgm`
`1eaba0a7a48bc6186e20d142d244af86c10c496717aa24ccc0b284fa9fe33f8e`.
Evidence SHA-256: `bus.csv`
`bd85576b0f034403ca93077dcc74f3e406a27ea9fbfaef11b00e06d18f9c96b2`;
`run2.wav`
`f1d0f9b2626186c2cdcef12a09a5adb713a72b5292dd123af0e2467aa526fb46`.

To reproduce, with MAME stopped, prepare a new disposable directory, copy the
project-local 63EMU DSK and EOU VHD into it, and create a fresh test disk with
`OPL_TEST_DISK=/path/to/private/test.dsk bash scripts/stage-opl-hardware.sh`.
Use ToolShed `os9 copy` and `os9 attr -e -pe` to add the root `cctplay` and
`build/clockpack`. Then run the pinned `coco` build with the copied images,
`-ext megamini -ext:megamini:slot4 fdc -flop1 /path/to/private/boot.dsk
-flop2 /path/to/private/test.dsk -hard1 /path/to/private/eou.vhd`, along with
`-ramsize 2M -video none -sound none -skip_gameinfo -nothrottle`, a suitable
`-rompath`, `-wavwrite /path/to/private/run.wav`, and
`-autoboot_script /absolute/path/to/mame/eou-smoke.lua -autoboot_delay 0`.
Set `MEGAMINI_EVIDENCE` to an existing writable output directory and, on the
tested macOS host, `SDL_VIDEODRIVER=dummy`. The script uses fixed emulated-time
commands; inspect screenshots and logs rather than assuming timing succeeded.

## Original-player loader fix (2026-11-10)

**Cause:** `$C9` is E$BPNum (bad path number), but the original error was a
secondary symptom. The unmodified player successfully read its VGM data into
an `$A000` mapping and cleared that mapping. Its uninitialized
`reservedMMUflag` then caused it to call F$ClrBlk on `$E000` although this load
had never reserved that mapping. The trace shows the extra F$ClrBlk at
67.689325 s, followed by the path error. Process memory is not assumed to be
zero-filled. This is consistent with the loader defect already documented in
`BASELINE.md`, now observed in the original OPL path.

The opt-in `LEGACY_LOADER_FIX` build clears the reservation sentinel at the
start of each VGM and CCT mapping sequence and saves the returned mapping base
across I$Read. It runs in user context and adds no interrupt masks. The
corrected VGM syscall trace shows the `$A000` clear, no `$E000` clear, and a
successful path close. The fix does not redesign legacy error cleanup or MMU
ownership. The same source changes were already present in the experimental
player; they are now available separately for the original player.

`bash scripts/build.sh` produces `build/cctlegacy` (module name `cctplay`),
while `build/cctplay` remains byte-identical to the tracked upstream binary.
Do not combine `LEGACY_LOADER_FIX` and `EXPERIMENTAL_PSG` defines. For the loader-only build tested in that run, ToolShed
`os9 ident` reported a reentrant program module, size 8,778, data size 1,944,
CRC `D35EB2` (good); the current build also includes the CCT fix below. To roll back the legacy correction, run the unchanged
`build/cctplay` or remove the `LEGACY_LOADER_FIX` build option.

| Check | Status | Evidence |
| --- | --- | --- |
| Exact formerly failing `/d1/opl3.vgm` | PASS | Corrected player detected OPL3, displayed `Playback complete!`, and returned to Shell. `exact-vgm/bank0.png` in the ignored evidence directory. |
| OPL output and natural stop | PASS for emulated output | Bank-0 `$B0=$31` at 67.20771 s, `$B0=$11` at 67.71290 s: 0.50519 s against a 0.5 s wait. The dedicated OPL WAV channels contained signal during the note and were silent afterward. Human listening and pitch comparison are NOT RUN. |
| Disk after corrected playback | PASS | A separate corrected-player run completed bank-0 and bank-1-address fixtures and listed `/d1` afterward. This does not establish bank-1 synthesis: the original player's reset/start sequence does not explicitly enable OPL3 mode before these generated fixtures. |
| CCT follow-up | FAIL | In a separate run the generated `opl2.cct` remained on the legacy playing screen for over 20 emulated seconds, beyond its one-second fixture duration. At that point the cause was uninvestigated. This run used disposable media and was terminated; see the subsequent correction below. |
| Multitasking, audio fidelity, physical hardware | NOT RUN | The corrected original player's OPL loop still masks IRQ/FIRQ throughout playback and can freeze EOU. This binary is a diagnostic comparison, not the multitasking solution. |

Artifacts are in ignored `build/legacy-loader-evidence/`, including baseline
and corrected syscall traces, the exact-fixture WAV, bus capture and screen
image. SHA-256 values: `cctlegacy`
`cea2e90ffcac41f5527aa3a287a943997310406ff6cc5f5bf19e5c165e56b81a`;
`opl3-quiet-tone.vgm`
`ad8a3d392caf1ef5b711be72d6e4060c01c4c3330ade1d2347e3d15ff083ab89`;
`exact-vgm/bus.csv`
`9f26cf1588bf9e46b485a0084487947ca129ed802195595f90eac3f17bb18f9a`;
`exact-vgm/run.wav`
`d3df0f64e0163bc4646b2eaf703d770c244b3d32ef4832ce158295a9ad62a0db`.

To reproduce, stage `build/cctlegacy` as executable `cctfix` on a disposable
copy of the OPL test disk with the generated `opl3.vgm`; use the same private
boot/VHD and MAME options described above, substituting
`mame/eou-legacy-loader.lua` as the autoboot script. Set `MEGAMINI_EVIDENCE`
and record `-wavwrite` to a private path. The test intentionally exercises the
original interrupt-masked playback loop. Never attach shared writable media.

## Legacy CCT end-marker correction (2026-11-10)

**Cause:** CCT files have no VGM loop offset, but the original CCT loader did
not initialize `vgmLoopCount`. At `$66`, the OPL decoder treated the arbitrary
byte as a VGM loop count and followed stale pointers. A host-only read tap at
`VGM_CHECK_FOR_LOOP` observed `$61` for the CCT fixture, then `$60`, `$5F`,
and so on; the stale loop block pointer was `$6D20`, start `$4173`. The
fixture did not deliberately request a loop, and `-l 0` did not initialize this
CCT-specific state. The experimental build had already corrected this.

The legacy correction initializes `vgmLoopCount` to zero on every CCT load,
so `$66` stops without dereferencing stale loop pointers. It does not alter VGM
loop behavior. `bash scripts/build.sh` builds both the unchanged upstream
baseline and corrected `build/cctlegacy`; `os9 ident` on the corrected build
reports good CRC `D4ECAD`, size 8,782, data 1,944, reentrant program module.
To roll back, use the unchanged baseline `build/cctplay` or omit
`LEGACY_LOADER_FIX`.

| Check | Status | Evidence |
| --- | --- | --- |
| Reproduce prior CCT failure | PASS | On the pre-fix build, following the same VGM then CCT sequence, the CCT loop check read `$61` and kept decrementing it; the Shell did not regain control before the run was terminated. |
| Same generated CCT, corrected build | PASS | Loop check read `$00` at 93.637705 s; screen showed `Playback complete!`, then Shell listed `/d1`. |
| Emulated CCT audio and stop | PASS | Bank-0 `$B0=$31` at 92.627316 s and `$B0=$11` at 93.132505 s: 0.505189 s against the fixture's 0.5-second hold. Dedicated OPL channels had nonzero PCM during the note and zero RMS at 94–96 s. Human listening and pitch comparison are NOT RUN. |
| VGM regression | PASS | The same session first played the formerly failing `opl3.vgm`, reached its end marker with loop count zero, and completed before the CCT command. |
| Broad CCT/M3U regression, other chips, real hardware | NOT RUN | One generated OPL2-format CCT does not establish general compatibility. The legacy playback loop still masks interrupts and is not a multitasking implementation. |

The test used an HD6309/2 MB EOU MAME boot with a private VHD, boot floppy and
fresh generated test floppy. `mame/eou-cct-regression.lua` reproduces the
VGM-then-CCT sequence using the same media and options described above; stage
`build/cctlegacy` as executable `/d1/cctfix`, set `MEGAMINI_EVIDENCE` to an
existing output directory, and record with `-wavwrite`. Its host tap assumes
the current `VGM_CHECK_FOR_LOOP` listing offset `$172E` and module base
`$C000`; recheck these if the build or load address changes. Inspect the
screenshots and logs, rather than assuming the fixed-time automation succeeded.

Artifacts are in ignored `build/cct-loop-evidence/`. SHA-256: corrected
`cctlegacy`
`aa4e40d3dd6f95aa96cafd0315db2102577063c6dd330ee327a2e238fd095b75`;
fixture `opl2-quiet-tone.cct`
`b1761d11f8e82a51237149beee0ab593708bfc7c5ab9402dbcdaa4fb913dca1d`;
`before/bus.csv`
`219e79997e67d09e17dc020ecbdf10b4d4d87067926826b90a5247a43b0cdbdd`;
`after/bus.csv`
`b9d69271c5bf3eee94ecc300b7a7a14e6bfcab949dce66c94272dc7c04740bfa`;
`after/run.wav`
`b27452cf825fdbebe91b63aad41c11331ed90461a03a102edb3b23ae69926480`.

**Interactive user observation:** The user ran the corrected CCT fixture and
confirmed that it displayed `Playback complete!` and returned to Shell. The
user heard only the louder `sust3.vgm` fixture; the quiet CCT and quiet OPL3 VGM
were not heard. This independently confirms interactive completion, not
human-audible CCT output or physical Mega Mini behavior.

## Audio-device audit and DOOM reproduction (2026-11-10)

The user reported that a CCT track played in the background to natural
completion while they accessed files, used an editor, and switched windows.
This is **PASS** for that observed interactive session; the track identity,
independent counter, precise timing and resource cleanup were not recorded.
The user also reported error 246 for `/h1/vgm/doom/01_title.vgm` and other
files in that folder, including when launched without `&`.

The title file was read from the user's mounted sample VHD into a private
temporary file, then tested on a fresh isolated EOU MAME boot with a separate
private copy on `/d1`. No copyrighted music is included in this repository.
Source size was 4,679 bytes; SHA-256 was
`241060dc4ac0bf03e39758829fe25f3f5622145a06b32724451bdb0715cd76fd`.
The VGM declares YMF262, and decodes to 1,337 register writes and 303,634
samples (6.885 seconds). This identifies only the specific title file, not
other tracks in the folder.

| Case | Status | Observation |
| --- | --- | --- |
| `cctopl -l 0` title, foreground | FAIL | Reproduced driver error 246. A host code tap reached `PSG_QUEUE_FAILED` with X=3, the driver's underrun state. The emitted bus sequence matched the first 571/1,337 source writes, with 0.586 s between first and last observed music writes. This distinguishes the observed underrun from a generic disk open failure. |
| `cctlegacy -l 0` same title, foreground | PASS for ordered writes and completion | Displayed `Playback complete!` and delivered all 1,337 source register/value pairs in order; first-to-last write time 7.012 s. The original loop masks interrupts, so this is not a multitasking test. |
| Queue load analysis | MEASURED | The VGM begins with 465 register writes at timestamp zero. The current ring has 240 records and services at most 16 per tick. Nineteen 60-Hz timestamp bins have more than 16 writes. These facts expose significant pressure but do not by themselves prove which producer/consumer timing detail causes the underrun. |
| MAME SCS/timer/reset audit | PASS, host-injected | All sixteen low-nibble selections read back; unsupported slot-6 writes did not start the OPL timer; slot-5 timer reached `$C0`; slot-6 reset did not clear it; slot-5 read reset did. Slot-16 extended-register storage returned `$04`. No UART, interrupt or analog-routing behavior is implied by that register readback. |
| MAME banks, pan and reset | PASS, host-injected PCM | OPL3 enabled; bank-0 left-only stimulus produced L/R RMS 360.03/0.00, bank-1 right-only 0.00/359.99, and reset 0.00/0.00. This measures MAME's five-channel WAV routing for these generated stimuli, not the physical Mega Mini analog output. |
| Physical versus emulated OPL | NOT RUN | Hardware timer, pitch, stereo, analog level, noise, envelope, reset and routing comparisons still require real-unit measurements. |

The MAME WAV, bus logs and screenshots are retained under ignored
`build/megamini-audit/`; the user's VHD and song must not be committed. The
trace uses host address taps, not an independent hardware instrument. The
thread's `cctopl` failure and the MAME hardware model are separate questions:
a queue underrun does not establish an emulator chip defect, and the original
player's success does not establish physical accuracy.

To repeat the isolated host audits, do not mount writable disks; set ROM paths
as for the CoCo-focused build:

```sh
SDL_VIDEODRIVER=dummy /path/to/mame/coco coco3h \
  -ext megamini -ext:megamini:slot4 fdc -rompath "$MAME_ROMPATH" \
  -video none -sound none -skip_gameinfo -nothrottle \
  -autoboot_script "$PWD/mame/opl-audit.lua" -autoboot_delay 0 -seconds_to_run 3
SDL_VIDEODRIVER=dummy /path/to/mame/coco coco3h \
  -ext megamini -ext:megamini:slot4 fdc -rompath "$MAME_ROMPATH" \
  -video none -sound none -skip_gameinfo -nothrottle \
  -wavwrite "$PWD/build/megamini-audit/stereo.wav" \
  -autoboot_script "$PWD/mame/opl-stereo-audit.lua" -autoboot_delay 0 -seconds_to_run 6
python3 scripts/analyze-mame-opl-stereo.py build/megamini-audit/stereo.wav
```

The bare-machine scripts inject accesses into the bus. The first uses short
frame intervals because the running BASIC ROM can otherwise reconfigure SCS;
they are not substitutes for guest-driven tests. `opl-audit.lua` prints PASS
or FAIL for each assertion; inspect its output. The PCM analyzer exits nonzero
on failure and expects five-channel 16-bit MAME output from this configuration.

For physical parity, run matching generated note and timer stimuli on the
physical unit and this MAME device, recording register/slot/reset sequences,
clock setting, 50/60-Hz mode, stereo audio connections, capture rate and levels.
Compare timer status, pitch/frequency and duration, panning, envelope/release,
silence after reset, and CTS/SCS interaction with the disk controller. Use
measurements with stated tolerances and retain both recordings and logs outside
Git. Then test real tracks and stop/restart under EOU load. UARTs, enhanced
interrupts, board timer, analog cart-port switch, full CTS routing, exact clock,
DAC routing, and electrical/bus timing remain explicitly unvalidated or
unimplemented. A physical matching result for the tested subset is not full
Mega Mini parity.

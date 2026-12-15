# Mega Mini OPL3 physical validation

Status: **first physical OPL3 note audible, faint; validation continues**. This record starts from `ff44d90` on
`feature/multitasking-eou`. The operator reports that the CoCo 3, CoCoSDC,
Mega Mini audio connection, amplified speakers, and Mac mini are connected.
The existing DriveWire app is running on the Mac mini. The operator mounted
the private test image and confirmed that `dir /x0` at the physical CoCo's
EOU Shell lists its directory. The player then printed
`Error: Not enough free RAM for that file. Aborted.` under both the DriveWire
boot and a boot without DriveWire using CoCoSDC drive 1. A foreground repeat
on the latter returned OS-9 error **207, Process Memory Full**. No remote
CoCo Shell transport is established. The later six-page player launched
without a reported error, but its first quiet tone was not audible. The
operator heard a slight click, described as the audio channel opening. After
correcting the CoCoSDC path to `/h1`, the operator heard a faint decaying
two-second note and repeated the command without error.

## Package and hardware audit

The disposable, ignored `build/opl-hardware-test.dsk` is a 40-track,
double-sided OS-9 RBF image. It contains a single-file `cctopl` package
(program, `OPLStream`, `/opls` descriptor), `cctstop`, one-second low-volume
OPL2 and OPL3 bank-0 tones, a separate OPL3 bank-1 tone, a ten-second
low-volume stop tone, generated OPL2 CCT, and a two-track M3U. The disk image
is not committed. Existing `cfg/` and `nvram/` files are untouched.

| Check | Status | Evidence and limit |
| --- | --- | --- |
| OS-9 headers and CRCs | PASS | ToolShed `os9 ident` reports good CRCs, reentrant `cctopl` program, `OPLStream` driver, and `opls` SCF descriptor. The combined package fits one 8 KB code block. |
| Private disk contents | PASS | ToolShed directory lists eight intended files; extracted `cctopl` matches `build/cctopl-standalone` byte for byte. No physical media changed. |
| Register banks and MPI slot | PASS in MAME; physical NOT RUN | The current production bus trace delivered 235 OPL address/data pairs in order at `$FF50/$FF51` and `$FF52/$FF53`, with virtual SCS slot 5 selected as low nibble 4 and live `$FF7F` restored after each pair. |
| Initial clear and mode | PASS in MAME; physical NOT RUN | Exactly one `$FF54` read preceded the initial mute/mode sequence, bracketed by MPI `$F4` selection and `$FF` restoration. The driver then writes bank-1 `$04=0`, followed by `$05=1` for OPL3 or `$05=0` for OPL2. Original `cctplay` also performs `$FF54` initial clear; the [Mega Mini manual](https://thezippsterzone.com/wp-content/uploads/2018/12/MEGAmini-manual.pdf) defines that read/write as chip reset. Reset pin pulse width and real chip response remain unmeasured. |
| Register-write delay | PASS in MAME; physical NOT RUN | The current production bus capture measured a 10.62 µs minimum address-to-data gap, above the [YMF262 datasheet](https://ardent-tool.com/datasheets/Yamaha_YMF262.pdf) minimum of 32 master clocks (about 2.24 µs at 14.318 MHz). Physical bus timing remains unmeasured. |
| Audio route and PIA | PASS by design; audible output NOT RUN | Testing uses the Mega Mini's low-level stereo jack into powered speakers. The player does not change `$FF42` audio selection or `$FF23` PIA. Internal cartridge-port mono audio needs source selection `$FF42` low bits 4 and separate PIA ownership; it is outside this stereo-jack test. |
| Stop and cleanup | PASS in MAME trace; physical NOT RUN | The driver writes a bounded 55-pair release/rhythm-off/key-off sequence at EOF and stop. MAME reported empty IRQ/VIRQ tables and restored allocation bitmaps; physical silence and CoCoSDC interaction remain unverified. |
| Established players | PASS for binary identity | Rebuild checks compare `cctirq`, `cctgmc`, `PSGStream`, `GMCStream`, and original `cctplay` with the prior checkpoint. Separate new live PSG/GMC playback is NOT RUN. |

The Mega Mini [manual](https://thezippsterzone.com/wp-content/uploads/2018/12/MEGAmini-manual.pdf)
specifies `$FF54` initial clear, virtual slot 5, banked ports, and the stereo
jack. The jack needs powered speakers or an amplified input. Its analog
`$FF42` selector applies to the separate mono cartridge audio path; changing
it for a stereo-jack test would disturb a shared MPI setting unnecessarily.
The production driver saves and restores the complete live `$FF7F` byte
around each reset or OPL pair, with IRQ/FIRQ masked only for that transaction.
No NitrOS-9 kernel or disk driver was changed.

## Connection audit

The operator mounted the generated tone disk through DriveWire 4 on a
PowerPC Mac using a 115200 bps serial connection and confirmed a directory
listing with `dir /x0` on the physical CoCo.

The first physical launch attempt was not an audio test: the player printed
`Error: Not enough free RAM for that file. Aborted.` The operator then booted
without DriveWire and mounted the private image on CoCoSDC drive 1, but the
same player message appeared. This literal string originates in `cct_os9.asm`
and is printed for multiple allocation and mapping failures; it does not
identify the failing OS-9 call. The operator's subsequent foreground photo
shows OS-9 error 207, **Process Memory Full**, after `cctopl -l 0
/d1/opl3.vgm`; `/d1` contains the test file. Another photo shows `mfree`
completing with 230 free 8 KB physical blocks (1,840 KB) on a reported 2 MB
CoCo 3. Those free blocks can be outside the player's 64 KB logical map, so
the photos do not imply that `F$MapBlk` has a free process slot. `mdir opls`
lists both `OPLStream` and `opls` after the failure, proving the modules are
resident but not which resource operation failed. DriveWire RAM use cannot
be assigned as the cause after the CoCoSDC-only repetition. Neither attempt
establishes OPL electrical or audio behavior.

An isolated private MAME boot using the same tone and a 512 KB EOU machine
returned to Shell without this error using the production standalone
package. A separate one-block `cctodbg` package was also loaded and completed
the one-second fixture in isolated 2 MB and 512 KB MAME boots. MAME has no
Mega Mini OPL audio in this configuration. These are program-launch checks,
not physical or audible OPL tests. NitrOS-9's `F$AllRAM` implementation
returns `E$NoRAM` (237) for a physical-block shortage; the observed 207
required a finer diagnostic. The driver-backed allocation adapter opens
`/opls` before calling its resource SetStat.

The first physical one-block diagnostic returned `cctodbg resource stage 2`
with OS-9 error 207. Stage 2 is the first and final VGM data-block request
for this short file, before the playback guard. Kernel `F$AllRAM` only returns
237 for physical-block shortage, so the driver path or IOMan dispatch is
implicated. A follow-up diagnostic distinguishes `/opls` open from its
allocation SetStat without changing the production build; its physical result
is recorded below.
An isolated 2 MB MAME fault build used the driver's existing second-allocation
failure injection and visibly printed `cctodbg resource stage 4`, followed
by OS-9 error 237. This verifies the diagnostic display and failure cleanup
path; it does not reproduce the physical error 207. The fault image is not
the image supplied for physical testing.
The refined diagnostic marks the adapter's `/opls` open as stage 5 and its
allocation SetStat as stage 6. The same isolated fault injection visibly
printed stage 6 and error 237. The private physical image was regenerated
with SHA-256 `b3d7c511f7beee4faf5dbddf0a10e365ede17b6c0d54abea6bb06cb93025c4de`.
On the physical CoCo, the operator ran that image and reported **stage 5,
error 207**. This places the failure in `I$Open /opls`, before the driver's
owned-block `F$AllRAM` service and before any OPL transaction. The production
player's generic RAM message obscured this distinction.

The operator then ran `pmap`. The physical screen photo shows `SYSTEM` DAT
entries `00, .., 05, 01, 02, 03, 04, 3F` for its eight logical 8 KB slots:
one slot is unmapped. The Shell and PMap processes show their normal separate
DAT images. Thus the photo rules out a completely occupied system DAT image,
but it does **not** report free 256-byte system pages or identify a failing
subcall within `I$Open`. It also does not contradict the earlier `mfree`
count: free physical blocks and usable system logical memory are different
resources. EOU kernel source shows `F$SRqMem` allocates in 256-byte system
pages and can propagate 207 from `FAllimgTarget`; this is a possible path,
not a proven cause in this boot.

The next private diagnostic, `build/opl-open-probe.dsk`, contains `cctoprb`,
`OPLProbe`, and `/opxp` with distinct names. `OPLProbe` requests the same
1,609-byte static driver storage as `OPLStream`, but its Init omits F$IRQ and
F$VIRQ registration. Its first resource SetStat deliberately returns 237,
so it cannot play music or touch OPL registers. If the physical result is
**stage 5 / 207**, device attachment or static storage is still failing;
if it is **stage 6 / 237**, real driver Init or IRQ/VIRQ registration is the
likely failure area. Any other result needs inspection. The generated image
has SHA-256
`95fea6ab2628e945bc77251a0d6c5f5cee1dac3b27898ce584a70717141a47e6`.
ToolShed `os9 ident` reports good CRCs and the combined package is 8,172
bytes, under one module block. An isolated 512 KB HD6309 EOU boot using
copied boot media and the private probe disk displayed `cctoprb resource
stage 6`, `Error #237 - RAM Full`, then returned to the Shell prompt. The
screen evidence is `opl-probe-complete.png` (local,
not committed). This verifies the probe's deliberate-stop path in MAME, not
its physical diagnosis or audio. The isolated MAME instance was stopped.
An earlier MCP start briefly launched a machine with canonical media before
that mount was noticed; it was stopped without issuing guest commands. No
media writes were requested, but boot-time writes cannot be ruled out.
Future MAME testing must launch only copied media. The physical probe is
**FAIL at stage 5 / error 207**: the operator mounted it on CoCoSDC drive 1
and reported the same failure during `/opxp` open. Because this driver's Init
does not register F$IRQ or F$VIRQ, those registrations are ruled out as the
immediate source of this 207. The full-sized probe still requests the same
1,609-byte system storage as production, so device attachment and system
storage remain possible causes. No OPL sound test was reached.

A second private `build/opl-tiny-probe.dsk` isolates storage size. Its
`cctotny`/`OPLPrbTiny`/`opxt` names avoid both resident earlier driver names.
It retains the same device manager, open/close path, and deliberate stage-6
stop, but has only **61 bytes** of driver storage. The intentionally omitted
queue and ownership arrays are never used: resource allocation returns 237
before playback, and Close skips their cleanup scan. The probe registers no
IRQ/VIRQ and cannot reach an OPL write. It is a diagnostic only and must not
be used as a music driver. The combined package is 8,142 bytes, under one
module block, with good ToolShed CRCs; the disk SHA-256 is
`5ace1e8f1483c74065aa52c47d57509a98eb873344db10538a68a039991f6f5a`.
An isolated 512 KB HD6309 EOU boot using copied media displayed stage 6,
error 237, then returned to Shell (screen evidence:
`opl-tiny-complete2.png`, local only). The physical
tiny probe returned **stage 6/error 237**, matching its deliberate stop.
Its `/opxt` open therefore succeeded with 61 bytes of driver storage,
while the otherwise equivalent 1,609-byte `/opxp` open failed with stage
5/error 207. This brackets the physical attachment limit for that boot
between 61 and 1,609 bytes; it does not yet establish the exact page
threshold or prove that a smaller music queue performs acceptably.

The next disposable image, `build/opl-size-probes.dsk`, contains three
distinct silent drivers requesting 1,385 bytes (six 256-byte pages),
1,129 bytes (five pages), and 873 bytes (four pages). Their names are
`cctop6`/`opx6`, `cctop5`/`opx5`, and `cctop4`/`opx4`. Each uses the same
open/close and deliberate stage-6 stop as the tiny probe; only unused
padding changes. All combined packages fit one module block with good
ToolShed CRCs. Its SHA-256 is
`35a81b99e5e5985a1ae9ba6f89b433f2b9ab5351a44817b0ce295a58224ba62e`.
In an isolated 512 KB HD6309 EOU boot using copied media, all three printed
stage 6/error 237 and returned to Shell. The final screen evidence is
`p4.png` (local, not committed). The
physical three-size test returned **stage 6/error 237 for all three**,
confirming that six, five, and four system-page storage requests opened on
that CoCo boot. The 1,609-byte seven-page request failed. The evidence
supports reducing the OPL driver's static storage to at most six pages;
it does not by itself prove that any candidate music queue is reliable.

The current opt-in `cctopl` build now uses a 240-record ring instead of 256.
Each record and its separate bank/marker byte remain intact; the producer
still waits on a full queue, and both head and tail wrap at 240. No event is
dropped or combined. This removes 80 bytes, taking OPLStream storage from
1,609 to **1,529 bytes (six pages)**. The IRQ uses one bounded common
head/count update for both normal and terminal records. The shorter help
line keeps the player, driver, and descriptor in one 8,192-byte module block;
`-l` remains the existing loop-count option. PSG/GMC builds
retain their 256-record rings; the original `cctplay` is untouched.

A generated 300-write OPL3 VGM exercised both sides of the 240-entry wrap
in isolated 2 MB HD6309 EOU MAME. A private host tap recorded 1,044
driver-PC port writes: **300/300 music pairs** exactly matched the source
bank/register/value sequence, preceded by 57 startup pairs and followed by
three complete 55-pair mute groups. The first music-to-mute interval was
1.001328 seconds for a 1.000-second source wait; Shell returned. The tap
also saw 13 later `$FF51` writes at unrelated program counters, excluded
from the driver sequence; no capture entries were dropped or invalidated.
The capture and screenshot are stored locally. This is **PASS** for MAME bus event
integrity and completion, **NOT RUN** for actual YMF262 audio or physical
six-page attachment. The prior authentic CCT queue-occupancy result reached
256, so full real-music timing under a 240-record ring remains to be tested.

An additional isolated 2 MB EOU run used a private copy of authentic
`love.cct` with the six-page player. During a bounded background prefix,
**7,473 consecutive music pairs** matched the decoded CCT source exactly
through 21.848 seconds of source timeline; 15,280 driver-PC port writes
included the 57-pair startup and two complete 55-pair stop mutes. Thirteen
unrelated `$FF51` writes were excluded by program counter. The observer
reported zero drops/invalidations. The Shell accepted `cctstop 3` and
returned a prompt. Relative to the first music event, the last captured
event was 30.92 ms late and the peak was 149.35 ms late. The earlier
256-record authentic prefix had a 149.22 ms peak over a longer 39.68-second
prefix, so these results do not show a material new peak, but their different
durations preclude a direct latency distribution comparison. Direct queue
occupancy/underrun counters, complete natural playback, physical sound, and
CoCoSDC native access remain **NOT RUN** for the smaller ring. The private
capture is `opl-real-capture.csv` and the
stop screenshot is `opl-real-stop.png` beside it; neither copyrighted track
nor captured media is committed.

The new private `build/opl-six-page-test.dsk` contains the revised standalone
`cctopl`, `cctstop`, and the original quiet OPL3/OPL2 fixtures and playlist.
It was generated with
`OPL_TEST_DISK=build/opl-six-page-test.dsk bash scripts/stage-opl-hardware.sh`,
without overwriting the earlier seven-page `opl-hardware-test.dsk`. Its
SHA-256 is
`be2cee9bed1d99c7f6f1da2209f297eef692a69640e8db53b2873b67e24a336c`.
ToolShed reports good CRCs and 1,529 bytes of driver data. The operator
reported no error when running its OPL3 bank-0 tone, but no audible note;
the note fixture's carrier level `$38` is about 42 dB below full scale and
its key-on lasts only half a second. The exact Shell return and hardware
register transactions were not observed independently. A separate ignored
`build/opl-audibility-test.dsk` uses the same player and driver, adding
`aud3.vgm` and `aud2.vgm`: one two-second note with carrier level `$18`
(about 18 dB below full scale). This is a controlled audibility diagnostic,
not a performance or musical fidelity test. Its SHA-256 is
`f122f87239b8906772710236c6fb720450e14dfcddb7907f2b77cb4f788c646c`.
Keep amplifier volume low before playing it. The stronger fixture's physical
result is **FAIL for audible note**: the operator again heard a slight
audio-opening click but no tone and reported no initial Shell error. Later
attempts of the same `cctopl -l 0 /d1/aud3.vgm` command returned the player's
generic `Error: File not found. Exiting.` plus OS-9 error **246 (Device Not
Ready)**. That error is from `I$Open` and does not prove the file was absent.
The operator rebooted before a read-only `/d1` check could be made, so loss
of CoCoSDC access after the first run is a hypothesis, not a finding. A
controlled `dir /d1` before playback and immediately after the first run,
without remount or reboot between, is pending.
The operator subsequently identified `/h1` as the correct real-hardware
CoCoSDC path. With `/h1/aud3.vgm`, the two-second tone was faint but audible,
like a single piano key decaying; repeated launches succeeded without error.
The fixture had carrier EG-TYP=0 and sustain level 7, so decay is consistent
with the programmed envelope. These observations establish physical note
generation and repeatable file opens, but do not yet establish clean sustained
playback, bank-1 output, OPL2, or full music. The prior `/d1` command targeted
the wrong descriptor for this hardware setup; its error 246 does not establish
lost MPI state. No `/d1` post-error readback was performed.

The next ignored `build/opl-h1-sustain-test.dsk` uses the same six-page OPL
driver and a player with corrected file-open wording. It adds `sust3.vgm`, `sust3b.vgm`, `sust2.vgm`, and
`sustop.vgm`. The new carrier has EG-TYP=1, sustain level 0, and total level
`$18`; it should hold a note for two seconds (ten seconds in `sustop.vgm`)
before release. Its `mixed.m3u` refers to `/h1` and the sustained OPL3/OPL2
controls. This disposable image has SHA-256
`d78417c7d0af03e356c3774480e18d850c43ae34a9222dbd19e0cbb823b18e0a`.
The new fixture is **NOT RUN on physical hardware**. Begin at low amplifier
volume. The previously staged `/d1` playlist is unsuitable for this mount.

[DriveWire 4 documentation](https://sourceforge.net/p/drivewireserver/wiki/Using_DriveWire/)
distinguishes disk protocol service from an interactive CoCo Shell. A
`TermPort` requires a compatible headless NitrOS-9 boot image; a remote Shell
through DriveWire `inetd` requires an already configured OS-9 service. Neither
is established for this CoCo. The running existing launcher may provide disk
service over the serial cable once the CoCo is on, but `-nomount` leaves
media selection to a separate explicit step and does not provide a remote
Shell. A person at the
CoCo must mount the private disk and type the initial commands unless an
already configured EOU remote terminal is demonstrated.
Do not send raw terminal bytes to DriveWire's disk serial stream.

## Staged physical procedure

Do not start a full track until the short tone, bank selection, silence and
Shell tests have passed. Record the CoCo model, CPU/RAM, EOU version, Mega
Mini firmware/slot arrangement, CoCoSDC driver/descriptor, and exact device
path. Use only the private test media; do not replace the boot disk or SD
card contents. Connect the Mega Mini stereo jack to a powered input at low
volume and power-cycle the CoCo before the first tone.

### Process-memory diagnostic gate

Until error 207 is localized, use the disposable
`build/opl-hardware-diagnostic.dsk`, generated by
`bash scripts/stage-opl-diagnostic.sh` after the normal IRQ build. It contains
the same `OPLStream` driver, descriptor, and low-volume one-second fixture in
a one-block standalone `cctodbg` package. Only the program's diagnostic name,
shorter error text, and one-byte failure-stage marker differ from `cctopl`.
Copy this ignored image to the CoCoSDC card as `OPLDIAG.DSK`, mount it as
drive 1, and boot EOU without DriveWire. At the physical Shell:

```text
dir /d1
load /d1/cctodbg
cctodbg -l 0 /d1/opl3.vgm
```

Photograph the complete output. If the resource error repeats, the added
`cctodbg resource stage N` line identifies the failed group: **1** full VGM
block allocation, **2** final VGM block allocation, **3** CCT block allocation,
**4** playback-map guard mapping, **5** `/opls` open, or **6** owned-block
SetStat. Stages 5 and 6 take precedence over the caller's 1–3 marker when
the adapter fails; a successful guard allocation restores stage 4 before
its `F$MapBlk`. Kernel `F$AllRAM` reports 237 on physical block exhaustion.
Do not start full music until this gate and the tone
pass. The diagnostic package is opt-in and does not replace `cctopl`.

The stage-5 result makes the next gate the separate open probe. Generate it
with `bash scripts/stage-opl-open-probe.sh` (the script refuses to overwrite an
existing image), copy `build/opl-open-probe.dsk` as `OPLPROBE.DSK` to disposable
CoCoSDC media, and mount it as drive 1. At the physical Shell, run:

```text
dir /d1
load /d1/cctoprb
cctoprb -l 0 /d1/opl3.vgm
```

Record the stage and error number. Stage 6/error 237 is the probe's expected
deliberate stop after a successful `/opxp` open. Stage 5/error 207 means the
failure persists without IRQ/VIRQ registration. This probe never generates
sound; do not interpret silence as an OPL hardware failure. Its distinct
driver and descriptor names avoid the resident `OPLStream` and `opls` modules.
The physical result was stage 5/error 207.

The next test uses `build/opl-tiny-probe.dsk`, generated by
`bash scripts/stage-opl-tiny-probe.sh`. Copy it as `OPLTINY.DSK` onto disposable
CoCoSDC media and mount as drive 1. At the physical Shell:

```text
dir /d1
load /d1/cctotny
cctotny -l 0 /d1/opl3.vgm
```

Record the stage and error number. Stage 6/error 237 is a successful device
open followed by the probe's deliberate stop. Stage 5/error 207 means the
problem persists even with only 61 bytes of driver storage. This test is
silent by design.

The operator reported **stage 6/error 237** for `cctotny`, confirming that
the 61-byte `/opxt` device opened on the physical CoCo. The next threshold
test uses the private `build/opl-size-probes.dsk`. Copy it as `OPLSIZES.DSK`
to disposable CoCoSDC media, mount as drive 1, and run in this order:

```text
load /d1/cctop6
cctop6 -l 0 /d1/opl3.vgm
load /d1/cctop5
cctop5 -l 0 /d1/opl3.vgm
load /d1/cctop4
cctop4 -l 0 /d1/opl3.vgm
```

Record stage/error for each. Stage 6/error 237 means that size opened;
stage 5/error 207 means attachment failed. The descending order tests the
smallest reduction first. These probes never play audio. If all three fail,
repeat the 61-byte control after a fresh boot before concluding that a
four-page allocation is intrinsically unavailable; loading several modules
can change the available memory.

The operator reported stage 6/error 237 for all three size probes. For the
next audio gate, copy `build/opl-six-page-test.dsk` to disposable CoCoSDC
media as `OPL6PG.DSK`, mount as drive 1, and **reboot EOU first** so it cannot
reuse the resident seven-page `OPLStream`. Load `/d1/cctopl`, verify `mdir
opls` shows the new `OPLStream`, then run the one-second quiet tone in the
foreground: `cctopl -l 0 /d1/opl3.vgm`. Record the exact text and whether a
brief low-volume tone and silence were heard. Do not proceed to full music
until this gate passes.

1. Copy the ignored private `build/opl-six-page-test.dsk` to the CoCoSDC
   card under a unique 8.3 name such as `OPL6PG.DSK`. Mount it as drive 1
   using the operator's normal CoCoSDC procedure (the
   [CoCo SDC guide](https://datassette.s3.us-west-004.backblazeb2.com/manuais/coco_sdc_user_guide.pdf)
   documents `DRIVE 1,"OPLTEST.DSK"` syntax before boot), leaving the boot
   image in drive 0 untouched. Boot EOU without DriveWire. At its Shell,
   verify `dir /d1` lists the eight test files and record `mfree` before
   loading. Confirm the actual EOU descriptor if `/d1` is unavailable. Load
   `cctopl` and `cctstop` from that device or install them in a disposable command
   directory.
2. Play one-second OPL3 bank 0 first, then bank 1, then OPL2. The Shell
   background PID must appear and the prompt must return. Listen at low
   volume for a clean brief tone and silence at each natural completion.

   ```text
   load /d1/cctopl
   load /d1/cctstop
   cctopl -l 0 /d1/opl3.vgm &
   cctopl -l 0 /d1/opl3b.vgm &
   cctopl -l 0 /d1/opl2.vgm &
   ```

3. Use the ten-second fixture for a controlled stop. While it sounds, run
   `dir /d1`, `mfree`, a counter or another ordinary Shell command, and
   `cctstop PID`. Confirm silence and continued keyboard/Shell response.
   Reap completed background children with Shell+'s `W`.

   ```text
   cctopl -l 0 /d1/stop.vgm &
   cctstop PID
   ```

4. Only after these pass, mount the separate ignored private real-track
   images: `build/opl-real-opl2.dsk` contains the local `love.cct` (OPL2 CCT
   header; 227.39-second decoded timeline), and `build/opl-real-opl3.dsk`
   contains the local `doom.vgm` (OPL3 VGM; 96.51-second decoded timeline,
   writes to both banks). Neither song is committed. Mount only while no
   emulator or physical driver has the image open. Capture actual audio from
   the Mega Mini jack if available. Test the generated OPL2 CCT on the tone
   disk separately, then the full generated two-track M3U.
5. For each run, record start/finish time, audible pitch and continuity,
   silence at EOF/stop, Shell and counter response, `procs`/`mfree` before
   and after, and the MPI selection before/after if a safe probe is
   available. Test CoCoSDC read-only listings and small reads during the
   ten-second tone; identify WD1773 emulation versus native
   `rbsuper/llcocosdc` service. Never equate MAME floppy timing with native
   CoCoSDC timing. Run a forced-termination case only after normal stop
   passes and verify that the driver and sound are cleaned up.

### Current CoCoSDC `/h1` procedure

The earlier `/d1` commands above record the initial test plan and attempts.
The operator's current real CoCoSDC mount uses `/h1`. With the private
`opl-h1-sustain-test.dsk` mounted there, cold boot EOU, set amplifier volume
low, and run the first sustained OPL3 control in the foreground:

```text
dir /h1
load /h1/cctopl
cctopl -l 0 /h1/sust3.vgm
dir /h1
```

Confirm a steady note for about two seconds, release/silence, a returned
prompt, and continued `/h1` access before trying `/h1/sust3b.vgm` (OPL3
bank 1), `/h1/sust2.vgm` (OPL2), the ten-second `/h1/sustop.vgm` stop case,
or `/h1/mixed.m3u`. Do not interpret the old `/d1` error 246 as evidence
about the `/h1` mount.

## Physical result ledger

| Test | Status | Observation |
| --- | --- | --- |
| Physical DriveWire private disk access | PASS | Operator reports `dir /x0` lists the staged image from the CoCo EOU Shell. This does not exercise CoCoSDC or audio. |
| DriveWire-boot player launch | FAIL | Player reports `Not enough free RAM for that file`; exact failing call undetermined. No OPL register or audio test occurred. |
| CoCoSDC drive-1 test disk access | PASS | Operator reports `/d1` lists `opl3.vgm` without DriveWire. This is an image access test, not a native-command timing measurement. |
| CoCoSDC-only player launch | FAIL | Foreground `cctopl -l 0 /d1/opl3.vgm` returned OS-9 error 207, Process Memory Full. `mfree` showed 230 free physical blocks; failing operation not yet isolated. |
| Diagnostic stage | PASS | First physical package returned stage 2 and OS-9 error 207 at the final VGM block request. More precise `/opls` open versus SetStat result pending. |
| Six-page OPL3 bank-0 quiet tone | FAIL for audible note | Operator reports no error and a slight click, but no tone. Carrier level `$38` and a half-second note may be below practical listening level; actual chip writes remain unobserved. |
| OPL3 initial clear and mode on Mega Mini | NOT RUN | CoCo reported connected; physical run pending. |
| OPL3 bank 0 audibility control on `/h1` | PASS for note generation | Operator heard a faint, decaying tone for about two seconds. Tone quality and level remain under investigation; no electrical trace or WAV captured. |
| Repeated open on `/h1` | PASS | Operator reports multiple runs of the same VGM without errors. Earlier `/d1` error 246 was from a path that is wrong for this CoCoSDC mount; no post-error readback was made. |
| Sustained OPL3 control on `/h1` | NOT RUN | New two-second sustain fixture staged; physical result pending. |
| OPL3 bank 1 tone | NOT RUN | Human audio and physical electrical response pending. |
| OPL2 low-volume tone | NOT RUN | Human audio and physical electrical response pending. |
| Stereo-jack output and final silence | NOT RUN | Powered speakers reported connected; listening test pending. |
| Graceful `cctstop` and forced termination | NOT RUN | Requires audible running tone. |
| Shell, keyboard and counter while playing | NOT RUN | Requires physical EOU boot. |
| CoCoSDC read-only disk activity | NOT RUN | Driver/mount path not yet observed. |
| Real OPL2 music and original OPL CCT | NOT RUN | Private local `love.cct` staged, not played. |
| Real OPL3 music | NOT RUN | Private local `doom.vgm` staged, not played. |
| Full M3U and cleanup | NOT RUN | Requires tone and stop gates first. |

**Release gate:** audible OPL2 and OPL3 playback on the physical Mega Mini,
responsive EOU Shell, silence after completion/stop, and no orphaned driver or
memory. MAME bus traces and a successful build cannot satisfy this gate.

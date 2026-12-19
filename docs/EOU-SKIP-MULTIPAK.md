# SKIP26 on a standard CoCo Multi-Pak

**PASS for the tested GMC and CoCoPSG music.** SKIP26 at `2f1b58b`
ran on Ample MAME 0.289 (ample-289-u2), coco3h, HD6309, 2 MiB,
`-ext multi -ext:multi:slot4 fdc`. Device listings confirmed the standard
Multi-Pak with no Mega Mini or YMF262. Each of eight launches used a
disposable copy of the boot helper, stock EOU and the private collection
on /h1. GShell, Calculator and Calendar stayed open.

## Repeat on the collection VHD

Start a foreground Shell and run `chx /h1`. Select a command matching
the installed hardware. The collection's start.m3u and doom.m3u require OPL.

| MAME cartridge options | Shell command | Observation |
| --- | --- | --- |
| `-ext:multi:slot1 gmc` | `cctplay /h1/lists/gmc01.m3u` | PASS, SN76489A VGM, 3 starts |
| `-ext:multi:slot2 ccpsg` | `cctplay /h1/lists/psg01.m3u` | PASS, YM2149 CCT, 3 starts |
| `-ext:multi:slot2 ccpsg` | `cctplay /h1/lists/ay01.m3u` | PASS, YM2149 VGM, 5 starts |
| Both above | GMC then PSG commands | PASS, Right, Left, Browse, Q S, restart, Q F and DIR during the last song |
| GMC slot 2 and CoCoPSG slot 1 | `cctplay -gmc 2 /h1/lists/gmc01.m3u` then `cctplay -psg 1 /h1/lists/psg01.m3u` | PASS, writes and changing audio on the selected cartridge |

In the first three runs, Right at 137 s followed by Q at 152 s and S at
154 s repeated the earlier Mega Mini schedules. The active playback
windows matched those captures in order and value for all 3,265 GMC
bytes, 3,634 PSG CCT register pairs and 1,487 PSG VGM register pairs.
This is a comparison of chip programming, not a listening test.
The cartridge WAV channels varied during playback and were flat in
post-stop samples. A flat trace can have a DC offset. The GMC channel
also varied before launch, so audio level alone cannot establish playback.

No queue starvation was observed. Each traced slot selection restored
$FF at $FF7F. Final system map, IRQ, service and DAT snapshots matched
their starting values. The boot helper, startup, OS9Boot and test VHD
compared equal. No player remained after cleanup.

## Missing hardware

- **PASS** for an OPL VGM from start.m3u. The player reported the
  missing chip and returned to Shell without starting a queue.
- **FAIL** for missing OPL detection on opl01.m3u (CCT). The panel
  advanced with no OPL device. Reproduced with both cartridges installed
  and with neither installed. The empty configuration was silent.
  In the skip build, VGM_LOADER_CHIP_CHECK_MMMPI checks oplDetectFlag.
  CCT_LOADER branches past CCT_LOADER_CHECK_FOR_MMMPI for chip types 1 and 2.
- **LIMITATION** with neither cartridge installed. Both GMC VGM and
  CoCoPSG CCT still started and advanced silently. Slot writes do not
  prove a cartridge is present. Reliable presence detection is unverified.

## Local evidence

Run `python3 standard/check.py` from build/skip with the saved captures.
The [measurement summary](eou-skip-multipak-checks.txt) records observations
including the expected failure cases. Local logs, device listings, WAVs,
screenshots and schedules stay in build/skip. Runs sgmc, spsg and say use
the three single-cartridge commands. sboth and sswap cover the two dual
configurations. sbase, sabsent and snoopl cover missing hardware.
Physical hardware, full-library playback, listening quality and heavy
disk stress with this MPI configuration are **NOT RUN**.

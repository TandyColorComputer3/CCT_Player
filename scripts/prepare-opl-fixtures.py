#!/usr/bin/env python3
"""Generate original, freely reproducible OPL IRQ trace and hardware fixtures."""
from pathlib import Path
import struct

OUT = Path('build')
OUT.mkdir(exist_ok=True)


def vgm(name, clock_offset, clock, commands, samples):
    header = bytearray(0x100)
    header[:4] = b'Vgm '
    struct.pack_into('<I', header, 8, 0x151)
    struct.pack_into('<I', header, clock_offset, clock)
    struct.pack_into('<I', header, 0x18, samples)
    struct.pack_into('<I', header, 0x34, 0x100 - 0x34)
    payload = header + bytearray(commands) + b'\x66'
    struct.pack_into('<I', payload, 4, len(payload) - 4)
    (OUT / name).write_bytes(payload)


# Two OPL3 register banks, repeated key-on, and full 8-bit register values.
# The FE/FF writes belong to the trace-only fixture; do not play on hardware.
trace = bytes([
    0x5e, 0x20, 0x01, 0x5f, 0x20, 0x01,
    0x5e, 0xb0, 0x20, 0x5e, 0xb0, 0x20,
    0x5f, 0xb0, 0x20, 0x5e, 0xfe, 0x55,
    0x5f, 0xff, 0xaa, 0x61, 0x44, 0xac,
    0x5e, 0xb0, 0x00, 0x5f, 0xb0, 0x00,
])
vgm('opl3-trace.vgm', 0x5c, 14_318_180, trace, 44_100)

# A single quiet OPL2-compatible voice for first physical-hardware test.
# Carrier level 0x38 is substantially attenuated; 0x3f is silent.
voice = [
    (0x01, 0x20), (0x20, 0x01), (0x23, 0x01),
    (0x40, 0x3f), (0x43, 0x38),
    (0x60, 0xf2), (0x63, 0xf2),
    (0x80, 0x77), (0x83, 0x77),
    (0xc0, 0x30), (0xa0, 0x98), (0xb0, 0x31),
]
def quiet_tone(opcode):
    tone = bytearray()
    for reg, value in voice:
        tone += bytes((opcode, reg, value))
    tone += b'\x61\x22\x56'  # one half-second at 44.1 kHz
    tone += bytes((opcode, 0xb0, 0x11))
    tone += b'\x61\x22\x56'
    return tone


tone = quiet_tone(0x5a)
vgm('opl2-quiet-tone.vgm', 0x50, 3_579_545, tone, 44_100)
vgm('opl3-quiet-tone.vgm', 0x5c, 14_318_180, quiet_tone(0x5e), 44_100)
vgm('opl3-bank1-quiet-tone.vgm', 0x5c, 14_318_180,
    quiet_tone(0x5f), 44_100)

# Physical audibility control after the first quiet tone proved inaudible.
# Carrier TL 0x18 is about 18 dB below full scale (versus 42 dB at 0x38).
# Hold a single note for two seconds; keep the amplifier volume low.
audible_voice = [(reg, 0x18 if reg == 0x43 else value)
                 for reg, value in voice]
for name, opcode, clock_offset, clock in (
    ('opl3-audibility-tone.vgm', 0x5e, 0x5c, 14_318_180),
    ('opl2-audibility-tone.vgm', 0x5a, 0x50, 3_579_545),
):
    commands = bytearray()
    for reg, value in audible_voice:
        commands += bytes((opcode, reg, value))
    commands += b'\x61\x22\x56' * 4  # four half-second waits
    commands += bytes((opcode, 0xb0, 0x11))
    vgm(name, clock_offset, clock, commands, 88_200)

# Sustained controls separate YMF262 output level from envelope decay. The
# earlier carrier had EG-TYP=0 and SL=7, explaining a soft piano-like fade.
# EG-TYP=1 and SL=0 hold the note while key-on remains set. The carrier TL
# stays 0x18; operator output is still attenuated, so begin at low volume.
sustained_voice = [(reg, {0x23: 0x21, 0x43: 0x18, 0x83: 0x04}.get(reg, value))
                   for reg, value in voice]
for name, opcode, clock_offset, clock, seconds in (
    ('opl3-sustain-tone.vgm', 0x5e, 0x5c, 14_318_180, 2),
    ('opl3-bank1-sustain-tone.vgm', 0x5f, 0x5c, 14_318_180, 2),
    ('opl2-sustain-tone.vgm', 0x5a, 0x50, 3_579_545, 2),
    ('opl3-sustain-stop.vgm', 0x5e, 0x5c, 14_318_180, 10),
):
    commands = bytearray()
    for reg, value in sustained_voice:
        commands += bytes((opcode, reg, value))
    commands += b'\x61\x22\x56' * (seconds * 2)
    commands += bytes((opcode, 0xb0, 0x11))
    commands += b'\x61\x22\x56'  # release before final driver silence
    vgm(name, clock_offset, clock, commands, seconds * 44_100 + 22_050)

# Ten seconds at the same low level gives a human time to test cctstop and
# Shell responsiveness. The first one-second tone remains the safety gate.
stop_tone = bytearray()
for reg, value in voice:
    stop_tone += bytes((0x5e, reg, value))
for _ in range(10):
    stop_tone += b'\x61\x44\xac'
stop_tone += b'\x5e\xb0\x11'
vgm('opl3-stop-tone.vgm', 0x5c, 14_318_180, stop_tone, 441_000)

# CCT header uses chip code 2 for OPL2 and starts commands at byte 6656.
# Keep this generated CCT small; it has no source attribution ambiguity.
cct = bytearray(6656)
cct[30] = 1
cct[34] = 2
cct[36:45] = b'MEGA MINI'
cct[100:108] = b'OPL TONE'
cct[140:149] = b'GENERATED'
(OUT / 'opl2-quiet-tone.cct').write_bytes(cct + tone + b'\x66')
(OUT / 'opl-mixed.m3u').write_bytes(b'#EXTM3U\r/d1/opl3.vgm\r/d1/opl2.vgm\r')
(OUT / 'opl-mixed-h1.m3u').write_bytes(
    b'#EXTM3U\r/h1/sust3.vgm\r/h1/sust2.vgm\r')

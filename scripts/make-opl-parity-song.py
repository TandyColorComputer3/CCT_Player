#!/usr/bin/env python3
"""Create an original short OPL3 melody for hardware/MAME comparisons."""
from pathlib import Path
import struct
import argparse

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('output', type=Path, nargs='?', default=Path('build/opl-parity-song.vgm'))
p.add_argument('--carrier-level', type=int, default=28, choices=range(64),
               help='OPL attenuation: 0 is loudest, 63 quietest; each step is 0.75 dB')
p.add_argument('--repeats', type=int, default=2, choices=range(1,17))
args = p.parse_args()
out = args.output
if out.exists():
    raise SystemExit(f"Refusing to overwrite {out}")
commands = bytearray()
elapsed = 0

def reg(bank, address, value):
    commands.extend((0x5e + bank, address, value))

def wait(samples):
    global elapsed
    assert 0 < samples <= 65535
    commands.extend((0x61, samples & 255, samples >> 8))
    elapsed += samples

def voice(bank, ch, pan, bright=False):
    # The first three OPL operator pairs are offset (0,3), (1,4), (2,5).
    mod, car = ch, ch + 3
    for base, m, c in (
        (0x20, 0x01, 0x21), (0x40, 0x28 if bright else 0x38, args.carrier_level),
        (0x60, 0xf2, 0xf2), (0x80, 0x74, 0x05), (0xe0, 0, 0),
    ):
        reg(bank, base+mod, m)
        reg(bank, base+car, c)
    reg(bank, 0xc0+ch, pan)

def key(bank, ch, midi, on):
    # YMF262 nominal synthesis rate 14.31818 MHz / 288, VGM chip clock below.
    frequency = 440.0 * 2.0 ** ((midi-69)/12.0)
    block = max(0, min(7, midi // 12 - 1))
    fnum = round(frequency * (2**(20-block)) / (14_318_180/288))
    assert 0 < fnum < 1024
    if on:
        reg(bank, 0xa0+ch, fnum & 255)
    reg(bank, 0xb0+ch, (0x20 if on else 0) | (block << 2) | (fnum >> 8))

reg(1, 0x05, 0x01)  # OPL3 mode: bank 1 and stereo routing.
reg(0, 0xbd, 0)     # Melodic mode.
voice(0, 0, 0x10, True)   # Left, bank 0.
voice(1, 0, 0x20, True)   # Right, bank 1.
voice(0, 1, 0x30, False)  # Centre accompaniment, bank 0.
wait(44_100)  # Let a tick-driven consumer finish instrument setup.

# Four original eight-note phrases, repeated with a higher answer.
phrases = [
    [60,64,67,72,71,67,64,62],
    [65,69,72,74,72,69,67,64],
    [67,71,74,79,76,74,71,67],
    [65,69,72,69,67,64,62,60],
]
bass = [48, 53, 55, 48]
for repeat in range(args.repeats):
    for bar, melody in enumerate(phrases):
        # Alternate lead between banks every phrase.
        bank = (bar + repeat) % 2
        key(0, 1, bass[bar], True)
        for index, note in enumerate(melody):
            note += 12 if repeat % 2 and bar == 2 else 0
            key(bank, 0, note, True)
            wait(8_820)  # 200 ms note; total step 250 ms.
            key(bank, 0, note, False)
            wait(2_205)
        key(0, 1, bass[bar], False)
wait(22_050)  # Allow envelope release.
commands.append(0x66)
header = bytearray(0x100)
header[:4] = b"Vgm "
struct.pack_into("<I", header, 8, 0x151)
struct.pack_into("<I", header, 0x18, elapsed)
struct.pack_into("<I", header, 0x34, 0x100 - 0x34)
struct.pack_into("<I", header, 0x5c, 14_318_180)
image = header + commands
struct.pack_into("<I", image, 4, len(image)-4)
out.parent.mkdir(parents=True, exist_ok=True)
out.write_bytes(image)
print(f"{out}: {elapsed/44100:.2f} seconds, {len(image)} bytes")

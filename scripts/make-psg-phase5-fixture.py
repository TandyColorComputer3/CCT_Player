#!/usr/bin/env python3
"""Generate original dense YM2149 music data for private MAME regression."""
import argparse
import struct
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('output', type=Path, help='new file in an ignored/private directory')
a = p.parse_args()
if a.output.exists():
    p.error('refusing to overwrite an existing fixture')
frames = 1800
header = bytearray(0x80)
header[:4] = b'Vgm '
struct.pack_into('<I', header, 8, 0x151)
struct.pack_into('<I', header, 0x18, frames * 735)
struct.pack_into('<I', header, 0x34, 0x4c)
struct.pack_into('<I', header, 0x74, 2_000_000)
header[0x78] = 0x10
data = bytearray((0xa0, 7, 0x3e, 0xa0, 8, 0x0f))
for i in range(frames):
    # Original deterministic variation of channel A's period; both register
    # writes are at the same timestamp, then wait one 60 Hz frame.
    data.extend((0xa0, 0, 120 + (i % 80), 0xa0, 1, 1, 0x62))
data.extend((0xa0, 8, 0, 0x66))
image = header + data
struct.pack_into('<I', image, 4, len(image)-4)
a.output.write_bytes(image)

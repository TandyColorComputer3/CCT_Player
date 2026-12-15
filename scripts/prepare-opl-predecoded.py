#!/usr/bin/env python3
"""Create a private, six-second predecoded OPL-prefix diagnostic input.

Do not commit the output if the source track is copyrighted. Format: big-endian
u16 record count followed by 5-byte records (deadline u16, bank u8, reg u8,
value u8); then one timed terminal record. Timestamps use the same 60 Hz ceiling
as the experimental producer. The file is loaded completely before playback.
"""
import argparse
import runpy
import struct
from pathlib import Path
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('source',type=Path);p.add_argument('output',type=Path)
p.add_argument('--seconds',type=float,default=6)
a=p.parse_args()
if not 0 < a.seconds <= 10:p.error('seconds must be in (0,10]')
decode=runpy.run_path(str(Path(__file__).with_name('analyze-opl-irq.py')))['decode']
_,writes,_=decode(a.source)
limit=int(a.seconds*44100)
rows=[((s+734)//735,b,r,v) for b,r,v,s in writes if s<=limit]
rows.append(((limit+734)//735,255,0,0))
data=struct.pack('>H',len(rows))+b''.join(struct.pack('>HBBB',*row) for row in rows)
if len(data)>11000:raise SystemExit(f'prefix exceeds diagnostic 11,000-byte buffer: {len(data)}')
a.output.write_bytes(data)
print(f'{len(rows)-1} writes, {len(data)} bytes, {a.seconds} seconds, terminal tick {rows[-1][0]}')

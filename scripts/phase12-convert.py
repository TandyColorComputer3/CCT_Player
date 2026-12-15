#!/usr/bin/env python3
"""Convert one supported YMF262 VGM to experimental C12 or inspect a C12 file."""
import argparse,json
from pathlib import Path
from coco_opl_format import NO_LOOP,decode,encode,parse_vgm
p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest='cmd',required=True)
c=sub.add_parser('convert');c.add_argument('source',type=Path);c.add_argument('destination',type=Path)
i=sub.add_parser('inspect');i.add_argument('source',type=Path);a=p.parse_args()
if a.cmd=='convert':
 source=parse_vgm(a.source);raw=encode(source);restored=decode(raw)
 assert all(source[k]==restored[k] for k in ('clock','total','events','loop_index','loop_sample'))
 with a.destination.open('xb') as f:f.write(raw)
 data=restored
else:data=decode(a.source.read_bytes())
print(json.dumps({'chip':'YMF262','clock_hz':data['clock'],'sample_rate':44100,'samples':data['total'],'events':len(data['events']),'blocks':data['blocks'],'loop':None if data['loop_index']==NO_LOOP else {'event_index':data['loop_index'],'sample':data['loop_sample']}},indent=2))

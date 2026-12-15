#!/usr/bin/env python3
"""Compare note/rhythm register write traces; not an acoustic onset detector."""
import argparse,json
from pathlib import Path
from coco_opl_format import decode,parse_vgm
p=argparse.ArgumentParser();p.add_argument('tracks',nargs='+',type=Path);p.add_argument('--c12-dir',required=True,type=Path);a=p.parse_args()
def signature(events):
 # Preserve exact time/bank/register/value, not merely high-level transitions.
 keys=[];rhythm=[];mode=[]
 for t,b,r,v in events:
  if 0xb0<=r<=0xb8:keys.append((t,b,r,v))
  if b==0 and r==0xbd:rhythm.append((t,b,r,v))
  if (b,r) in ((0,2),(0,3),(0,4),(0,8),(1,4),(1,5)):mode.append((t,b,r,v))
 return keys,rhythm,mode
for path in sorted(a.tracks):
 source=parse_vgm(path);converted=decode((a.c12_dir/(path.stem+'.c12')).read_bytes())
 x=signature(source['events']);y=signature(converted['events']);assert x==y
 print(json.dumps({'track':path.name,'key_on_writes':sum(bool(e[3]&0x20) for e in x[0]),'key_off_writes':sum(not(e[3]&0x20) for e in x[0]),'rhythm_register_writes':len(x[1]),'timer_mode_writes':len(x[2]),'exact_timed_signatures':True}))

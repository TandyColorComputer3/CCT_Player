#!/usr/bin/env python3
"""Analyze private VGM tracks; output aggregate JSON and optional C12 files."""
import argparse,collections,hashlib,json,math,runpy
from pathlib import Path
from coco_opl_format import NO_LOOP,decode,encode,parse_vgm
p=argparse.ArgumentParser();p.add_argument('tracks',nargs='+',type=Path);p.add_argument('--out',type=Path);a=p.parse_args()
if a.out:a.out.mkdir(parents=True,exist_ok=True)
old=runpy.run_path('scripts/analyze-opl-irq.py')['decode']
rows=[]
for path in sorted(a.tracks):
 s=parse_vgm(path);e=s['events'];blob=encode(s);d=decode(blob)
 assert all(s[k]==d[k] for k in ('clock','total','events','loop_index','loop_sample'))
 _,old_events,old_total=old(path)
 assert [(t,b,r,v) for b,r,v,t in old_events]==e and old_total==s['total']
 if a.out:(a.out/(path.stem+'.c12')).write_bytes(blob)
 times=[x[0] for x in e];freq=collections.Counter(times);peaks={}
 for ms in (10,100,500,1050,1500):
  width=ms*44100/1000;lo=0;best=(0,0,0)
  for hi,t in enumerate(times):
   while t-times[lo]>=width:lo+=1
   if hi-lo+1>best[0]:best=(hi-lo+1,lo,hi+1)
  peaks[str(ms)]={'writes':best[0],'start_sample':times[best[1]]}
  if ms in (1050,1500):
   window=e[best[1]:best[2]];offset=window[0][0]
   sub=dict(clock=s['clock'],total=window[-1][0]-offset,events=[(t-offset,b,r,v) for t,b,r,v in window],loop_index=NO_LOOP,loop_sample=0)
   peaks[str(ms)]['c12_standalone_bytes']=len(encode(sub))
 state={};unchanged=changed=unknown=consecutive=sensitive=0; banks=[0,0];samecounts=collections.Counter()
 prev=None
 for t,b,r,v in e:
  banks[b]+=1;key=(b,r)
  if key not in state:unknown+=1
  elif state[key]==v:
   unchanged+=1;samecounts[f'{b}:{r:02x}']+=1
   if (r>=0xb0 and r<=0xb8) or (b==0 and r in (0x02,0x03,0x04,0x08,0xbd)) or (b==1 and r in (0x04,0x05)):sensitive+=1
  else:changed+=1
  if prev==(b,r,v):consecutive+=1
  state[key]=v;prev=(b,r,v)
 gaps=[y-x for x,y in zip(times,times[1:]) if y>x];gaps.sort()
 pct=lambda q:gaps[math.ceil(len(gaps)*q)-1] if gaps else 0
 rows.append(dict(track=path.name,sha256=hashlib.sha256(path.read_bytes()).hexdigest(),writes=len(e),duration_samples=s['total'],source_header_samples=s['source_total'],duration_seconds=s['total']/44100,loop=(None if s['loop_index']==NO_LOOP else {'event_index':s['loop_index'],'sample':s['loop_sample']}),bank0=banks[0],bank1=banks[1],max_simultaneous=max(freq.values(),default=0),peak=peaks,average_writes_per_second=len(e)/(s['total']/44100) if s['total'] else 0,register_first_write=unknown,register_value_changes=changed,register_equal_previous=unchanged,consecutive_same_register_value=consecutive,equal_prior_sensitive=sensitive,top_equal_registers=samecounts.most_common(6),zero_wait_between_writes=sum(1 for x,y in zip(times,times[1:]) if x==y),positive_gap_p50_samples=pct(.5),positive_gap_p95_samples=pct(.95),positive_gap_max_samples=max(gaps,default=0),source_bytes=s['raw_bytes'],scalar_5byte_bytes=5*len(e),c12_bytes=len(blob),c12_blocks=d['blocks'],format_removed_writes=0))
print(json.dumps({'tracks':rows,'count':len(rows),'semantics':'all original writes retained; repeated values are observations, not proof of redundancy'},indent=2))

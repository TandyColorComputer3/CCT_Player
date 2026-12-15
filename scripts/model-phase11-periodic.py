#!/usr/bin/env python3
"""Illustrative periodic-scheduler model; NO timer is configured or tested.

Uses a local 1.5-second VGM window, exact original source timestamps and a
preloaded, ordered queue. IRQ/body costs are assumptions, not GIME measures.
A single periodic interrupt is charged even when no event is due. No producer,
GShell, disk, IRQ stacking, hardware wait state or physical validation.
"""
import argparse,hashlib,json,math,runpy
from pathlib import Path
CPU=1789772; RATE=44100
p=argparse.ArgumentParser(description=__doc__);p.add_argument('vgm',type=Path);a=p.parse_args()
_,writes,_=runpy.run_path('scripts/analyze-opl-irq.py')['decode'](a.vgm)
w=[w for w in writes if 0<=w[3]<66150];assert w and w[0][3]==0
samples=[x[3] for x in w]
def scenario(hz,cap):
 idx=tick=0;late=[];work=0;busy=0;empty=0;maximum=0
 while idx<len(w):
  start=(tick*CPU)//hz;eventstart=idx
  while idx<len(w) and idx-eventstart<cap and samples[idx]*CPU<=start*RATE:
   # Hypothetical body: first data at +150 CPU cycles, later at +170.
   data=start+150+(idx-eventstart)*170
   late.append((data/CPU-samples[idx]/RATE)*1000);idx+=1
  n=idx-eventstart
  if n:busy+=1
  else:empty+=1
  # Assumed combined vector-to-resume base 1500 plus 170 per event. This
  # is illustrative, not a measured complete interrupt or a WCET bound.
  cost=1500+170*n;work+=cost;maximum=max(maximum,cost);tick+=1
 elapsed=(tick*CPU)//hz
 v=sorted(late)
 return dict(hz=hz,cap=cap,events=len(late),busy_callbacks=busy,empty_callbacks=empty,
             p95_ms=v[math.ceil(.95*len(v))-1],max_ms=max(v),end_ms=late[-1],
             first_to_last_drift_ms=late[-1]-late[0],estimated_cycles=work,
             estimated_irq_share=work/elapsed,model_max_irq_cycles=maximum)
out={'source_sha256':hashlib.sha256(a.vgm.read_bytes()).hexdigest(),'events':len(w),
     'source_window_ms':1500,'warning':'HYPOTHETICAL periodic timer; not MAME, not hardware and not complete CPU cost',
     'assumptions':{'cpu_hz':CPU,'source_sample_hz':RATE,'first_data_cycles':150,'per_event_cycles':170,'vector_to_resume_base_cycles':1500},
     'scenarios':[scenario(h,c) for h,c in [(60,14),(120,7),(120,14),(240,7)]]}
print(json.dumps(out,indent=2))

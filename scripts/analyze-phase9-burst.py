#!/usr/bin/env python3
"""Compare MAME port pairs to one private VGM's simultaneous first burst."""
import csv,math,runpy,statistics,sys
from pathlib import Path
rows=list(csv.DictReader(open(sys.argv[1],newline='')))
decode=runpy.run_path('scripts/analyze-opl-irq.py')['decode'];_,writes,_=decode(Path(sys.argv[2]));expected=[w for w in writes if w[3]==writes[0][3]]
assert any(r['kind']=='passed' for r in rows)
ports=[r for r in rows if r['kind'].startswith('port-')]
assert len(ports)==len(expected)*2,(len(ports),len(expected))
actual=[];times=[]
for i,want in enumerate(expected):
 a,d=ports[2*i:2*i+2]
 _,aa,av=a['kind'].split('-');_,da,dv=d['kind'].split('-')
 addr=int(aa,16); bank=(addr-0xff50)//2
 assert addr in (0xff50,0xff52) and int(da,16)==addr+1
 actual.append((bank,int(av,16),int(dv,16)))
 assert actual[-1]==want[:3],(i,actual[-1],want)
 times.append(int(d['cycle']))
firstport=next(i for i,r in enumerate(rows) if r['kind'].startswith('port-'))
epoch=next(int(r['cycle']) for r in reversed(rows[:firstport]) if r['kind']=='irq')
lat=[(t-epoch)*1000/1789772 for t in times]
irq=None;count=0;dur=[]
for r in rows:
 if r['kind']=='irq':irq=int(r['cycle']);count=0
 elif r['kind'].startswith('port-'):count+=1
 elif r['kind']=='irq-exit' and irq is not None:
  if count:dur.append((int(r['cycle'])-irq,count//2))
  irq=None
v=sorted(lat)
print(f'PASS: {len(actual)} ordered writes, source sample {writes[0][3]}, anchored at first service entry')
print(f'lateness ms p50={statistics.median(v):.3f} p95={v[math.ceil(len(v)*.95)-1]:.3f} max={max(v):.3f}; first-to-last drift={lat[-1]-lat[0]:.3f}')
print(f'busy IRQ services={len(dur)}; entry-to-last-instruction cycles min={min(x[0] for x in dur)} median={statistics.median(x[0] for x in dur):g} max={max(x[0] for x in dur)}; maximum writes={max(x[1] for x in dur)}')
print('Initial service alignment is assumed; CPU interrupt stacking and physical hardware are not measured.')

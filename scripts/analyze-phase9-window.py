#!/usr/bin/env python3
"""Compare a private 1.5-second predecoded source window to MAME bus writes."""
import csv,math,runpy,statistics,sys
rows=list(csv.DictReader(open(sys.argv[1],newline='')))
decode=runpy.run_path('scripts/analyze-opl-irq.py')['decode'];_,writes,_=decode(sys.argv[2]);expected=[w for w in writes if 0<=w[3]<66150]
assert any(r['kind']=='passed' for r in rows)
ports=[r for r in rows if r['kind'].startswith('port-')]
assert len(ports)==len(expected)*2,(len(ports),len(expected))
times=[]
for i,w in enumerate(expected):
 a,d=ports[2*i:2*i+2];_,aa,av=a['kind'].split('-');_,da,dv=d['kind'].split('-')
 addr=int(aa,16);assert addr in (0xff50,0xff52) and int(da,16)==addr+1
 assert ((addr-0xff50)//2,int(av,16),int(dv,16))==w[:3],i
 times.append(int(d['cycle']))
first=next(i for i,r in enumerate(rows) if r['kind'].startswith('port-'))
epoch=next(int(r['cycle']) for r in reversed(rows[:first]) if r['kind']=='irq')
lat=[(t-epoch)*1000/1789772-w[3]*1000/44100 for t,w in zip(times,expected)]
v=sorted(lat);dur=[];irq=None;count=0
for r in rows:
 if r['kind']=='irq':irq=int(r['cycle']);count=0
 elif r['kind'].startswith('port-'):count+=1
 elif r['kind']=='irq-exit' and irq is not None:
  if count:dur.append((int(r['cycle'])-irq,count//2))
  irq=None
print(f'PASS: {len(expected)} ordered writes, 1.5-second source window; predecoded and preloaded')
print(f'lateness ms p50={statistics.median(v):.3f} p95={v[math.ceil(len(v)*.95)-1]:.3f} p99={v[math.ceil(len(v)*.99)-1]:.3f} max={max(v):.3f}, end={lat[-1]:.3f}, drift={lat[-1]-lat[0]:.3f}')
print(f'busy IRQ services={len(dur)}, service cycles median={statistics.median(x[0] for x in dur):g} max={max(x[0] for x in dur)}, max writes={max(x[1] for x in dur)}')
print('Source zero aligned to first service; due times rounded up to 60 Hz. No producer, physical validation, dispatch stacking, or fairness claim.')

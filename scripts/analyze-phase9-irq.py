#!/usr/bin/env python3
"""Measure matched vector-fetch to first post-RTI opcode; exclude CPU stacking."""
import collections,csv,math,statistics,sys
rows=list(csv.DictReader(open(sys.argv[1],newline='')))
vector=entry=exit_=rti=None
samples=[]
for r in rows:
    k=r['kind'];c=int(r['cycle'])
    if k=='cpu-vector':vector=c;entry=exit_=rti=None
    elif k=='irq' and vector is not None:entry=c
    elif k=='irq-exit' and entry is not None:exit_=c
    elif k=='cpu-rti' and exit_ is not None:rti=c
    elif k=='cpu-resume' and rti is not None:
        samples.append((c-vector,entry-vector,exit_-entry,rti-exit_,c-rti))
        vector=entry=exit_=rti=None
assert len(samples)>=80, len(samples)
for i,name in enumerate(('vector-to-resume','vector-to-audio','audio-body','audio-exit-to-rti','rti-to-resume')):
    a=sorted(x[i] for x in samples);p95=a[math.ceil(len(a)*.95)-1]
    print(f'{name}: n={len(a)} min={a[0]} median={statistics.median(a):g} p95={p95} max={a[-1]} cycles')
print('CPU recognition/stacking before vector fetch is NOT included.')

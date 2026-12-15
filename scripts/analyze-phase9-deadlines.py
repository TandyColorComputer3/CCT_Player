#!/usr/bin/env python3
"""Optimistic offline bounds on timestamped local VGM events; NOT a MAME test.

Preloaded input; no producer, disk, IRQ dispatch, mute or other tasks. At each
60-Hz service entry, serve only events already due, in order, with the measured
Phase 8 synthetic first-data and inter-write cycle spans. Compare a measured
12-write cap with a hypothetical 24-write cap. The latter is not implemented or
approved. Also compute a datasheet-only serialization bound, assuming the
unverified 14.31818 MHz master clock and 32 clocks between bus operations.
"""
import argparse, hashlib, json, math, runpy, statistics
from pathlib import Path

CLOCK=1789772
RATE=44100
FIRST=91
NEXT=115
TAIL=58

def percentile(v,p):
    v=sorted(v)
    return v[math.ceil(len(v)*p)-1]

def measure(events,cap):
    deadlines=[(sample*CLOCK)//RATE for _,_,_,sample in events]
    idx=tick=0; lat=[]; services=0; maxbacklog=0
    while idx<len(events):
        start=(tick*CLOCK)//60
        if start<deadlines[idx]:
            tick=max(tick+1,(deadlines[idx]*60)//CLOCK)
            continue
        end=idx
        while end<len(events) and deadlines[end]<=start:end+=1
        maxbacklog=max(maxbacklog,end-idx)
        n=min(cap,end-idx)
        for j in range(n):lat.append(start+FIRST+j*NEXT-deadlines[idx+j])
        idx+=n;tick+=1;services+=1
    ms=lambda v:v*1000/CLOCK
    return dict(cap=cap,events=len(lat),services=services,
                model_irq_cycles=FIRST+(cap-1)*NEXT+TAIL,
                max_backlog=maxbacklog,p50_late_ms=ms(percentile(lat,.50)),
                p95_late_ms=ms(percentile(lat,.95)),p99_late_ms=ms(percentile(lat,.99)),
                max_late_ms=ms(max(lat)),end_late_ms=ms(lat[-1]),
                first_to_last_drift_ms=ms(lat[-1]-lat[0]))

def hardware_floor(events):
    # Optimistic bound only: first address may be at deadline, first data one
    # minimum gap later; then 64 master clocks from each data to the next.
    # No CPU, slot selection or hardware-specific bus constraints included.
    t=-1.;lat=[]
    for _,_,_,sample in events:
        deadline=sample/RATE
        t=max(deadline+32/14318180,t+64/14318180)
        lat.append((t-deadline)*1000)
    return dict(max_late_ms=max(lat),end_late_ms=lat[-1],
                assumed_master_hz=14318180,not_verified_on_board=True)

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('vgm',type=Path);p.add_argument('--start',type=int,default=0,help='first sample')
p.add_argument('--duration-ms',type=int,default=1500);a=p.parse_args()
decode=runpy.run_path(str(Path(__file__).with_name('analyze-opl-irq.py')))['decode']
_,source,_=decode(a.vgm)
end=a.start+a.duration_ms*RATE/1000
events=[(b,r,v,s-a.start) for b,r,v,s in source if a.start<=s<end]
assert events
out=dict(track=a.vgm.name,sha256=hashlib.sha256(a.vgm.read_bytes()).hexdigest(),
         start_sample=a.start,duration_ms=a.duration_ms,event_count=len(events),
         first_sample_events=sum(e[3]==events[0][3] for e in events),
         assumed_preloaded=True,no_irq_dispatch_or_os_load=True,
         fixed12=measure(events,12),deadline_due_only12=measure(events,12),
         hypothetical24=measure(events,24),chip_serialization_floor=hardware_floor(events))
print(json.dumps(out,indent=2))

#!/usr/bin/env python3
"""Measure timestamp burst demand without storing or distributing music data."""
import argparse
import collections
import hashlib
import json
import math
import runpy
from pathlib import Path

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('tracks',nargs='+',type=Path)
p.add_argument('--irq-budget',type=int,default=12)
p.add_argument('--hz',type=int,default=60)
a=p.parse_args()
if a.irq_budget<1 or a.hz<1: p.error('budget and tick frequency must be positive')
decode=runpy.run_path(str(Path(__file__).with_name('analyze-opl-irq.py')))['decode']
results=[]
for path in a.tracks:
    try:
        mode,writes,samples=decode(path)
        bins=collections.Counter((x[3]*a.hz+44099)//44100 for x in writes)
        exact=collections.Counter(x[3] for x in writes)
        startup=exact.get(0,0)
        results.append({'file':path.name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
            'mode':'OPL3' if mode else 'OPL2','source_seconds':samples/44100,
            'writes':len(writes),'timestamp_zero_writes':startup,
            'max_same_timestamp':max(exact.values(),default=0),
            'max_writes_per_tick_bin':max(bins.values(),default=0),
            'bins_over_budget':sum(n>a.irq_budget for n in bins.values()),
            'startup_min_service_ticks':math.ceil(startup/a.irq_budget),
            'status':'PASS parsed'})
    except (ValueError,IndexError,OverflowError) as exc:
        results.append({'file':path.name,'status':'FAIL parse','error':str(exc)})
print(json.dumps({'clock_hz':a.hz,'budget':a.irq_budget,'tracks':results},indent=2))
if any(row['status']!='PASS parsed' for row in results): raise SystemExit(1)

#!/usr/bin/env python3
"""Summarize host-tapped legacy queue CSV; times are emulated seconds.

These legacy captures sample on IRQ/append entry, not at every state change.
Gaps between append attempts are not automatically process starvation: a full
queue, no work, loading, and exit can all produce gaps.
"""
import argparse
import json
import math
import re
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('capture', type=Path)
p.add_argument('--start', type=float, default=0)
p.add_argument('--end', type=float, default=float('inf'))
a = p.parse_args()
pattern = re.compile(r'^(\d+(?:\.\d+)?),(irq-enter|append-enter),[^,]+,[^,]+,count([0-9a-fA-F]{4}),tick([0-9a-fA-F]{4}),state([0-9a-fA-F]{2}),budget([0-9a-fA-F]{4}),under([0-9a-fA-F]{4})')
rows=[]
for line in a.capture.open():
    m=pattern.match(line)
    if not m: continue
    t=float(m[1])
    if a.start <= t <= a.end:
        rows.append((t,m[2],*(int(v,16) for v in m.groups()[2:])))
irq=[r for r in rows if r[1]=='irq-enter' and r[4]==1]
app=[r for r in rows if r[1]=='append-enter' and r[4]==1]
if not irq:
    raise SystemExit('No running IRQ-entry samples in selected time range')
values=sorted(r[2] for r in irq)
def pct(p): return values[math.ceil((len(values)-1)*p)]
gaps=[(b[0]-x[0],x[0],b[0],x[2],b[2]) for x,b in zip(app,app[1:])]
result={'range_emulated_seconds':[irq[0][0],irq[-1][0]],'running_irq_samples':len(irq),
        'append_attempt_samples':len(app),'sampled_occupancy':{'min':values[0],
        'median':pct(.5),'p95':pct(.95),'max':values[-1]},
        'last_budget_counter':irq[-1][5], 'last_observed_underrun_counter':max(r[6] for r in rows),
        'longest_gap_between_append_attempts':None}
if app:
    result['time_since_last_append_at_last_running_irq'] = max(0, irq[-1][0] - app[-1][0])
    result['last_append_attempt_time'] = app[-1][0]
if gaps:
    d,start,end,before,after=max(gaps)
    result['longest_gap_between_append_attempts']={'seconds':d,'from':start,'to':end,
                                                   'count_before':before,'count_after':after}
print(json.dumps(result,indent=2))

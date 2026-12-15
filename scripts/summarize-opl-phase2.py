#!/usr/bin/env python3
"""Summarize optional host CSV from opl-gshell-capture.lua.

Times are emulated, process queue state is sampled once per video frame, and
append events are attempts. Consecutive runnable samples provide only a lower
bound on a scheduling gap; no result proves the cause of descheduling.
"""
import argparse
import collections
import csv
import json
import statistics
from pathlib import Path
p=argparse.ArgumentParser(description=__doc__);p.add_argument('capture',type=Path);a=p.parse_args()
with a.capture.open(newline='') as f: rows=list(csv.DictReader(f))
start=next((x for x in rows if x['kind']=='start'),None)
if not start:raise SystemExit('driver did not start')
first=float(start['time']);irq=[x for x in rows if x['kind']=='irq' and x['state']=='1']
append=[x for x in rows if x['kind']=='append' and x['state']=='1']
producer=next((x['current'] for x in rows if x['kind']=='append'),None)
process=[x for x in rows if x['kind'].startswith('proc-')]
if not irq:raise SystemExit('no running IRQ records')
durations=[];entry=None
for x in rows:
 if x['kind']=='irq':entry=float(x['time'])
 elif x['kind']=='irq-exit' and entry is not None:
  durations.append((float(x['time'])-entry)*1000);entry=None
runs=[];run=[]
for x in process:
 condition=x['kind']=='proc-active' and x['current']!=producer
 if condition:
  if run and float(x['time'])-float(run[-1]['time'])>.025:runs.append(run);run=[]
  run.append(x)
 elif run:runs.append(run);run=[]
if run:runs.append(run)
runnable=max(((float(x[-1]['time'])-float(x[0]['time']),len(x)) for x in runs),default=(0,0))
under=next((x for x in rows if x['kind']=='irq' and x['state']=='3'),None)
complete=next((x for x in rows if x['kind']=='irq' and x['state']=='2'),None)
count=sorted(int(x['count']) for x in irq)
res={'first_irq':first,'producer_pid':producer,'sampled_min_queue':min(count),'sampled_max_queue':max(count),
 'median_queue':statistics.median(count),'append_attempts':len(append),'sampled_underrun':bool(under),
 'underrun_after_start_s':float(under['time'])-first if under else None,
 'sampled_complete':bool(complete),'process_samples':dict(collections.Counter(x['kind'] for x in process)),
 'sampled_runnable_not_current_longest_span_s':runnable[0], 'sampled_runnable_not_current_frames':runnable[1],
 'irq_pairs':len(durations),'irq_max_ms':max(durations) if durations else None,
 'irq_p95_ms':sorted(durations)[round((len(durations)-1)*.95)] if durations else None}
print(json.dumps(res,indent=2))

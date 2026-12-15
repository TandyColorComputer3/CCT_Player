#!/usr/bin/env python3
"""Summarize captured IRQ spans while source writes occur (a lower bound)."""
import csv,math,statistics,sys
r=list(csv.DictReader(open(sys.argv[1],newline='')))
ports=[int(x['cycle']) for x in r if x['kind'].startswith('port-')]
assert ports
first=ports[0];last=ports[-1]
v=entry=exit=rti=None;count=0;samples=[]
for x in r:
 k=x['kind'];c=int(x['cycle'])
 if k=='cpu-vector':v=c;entry=exit=rti=None;count=0
 elif k=='irq' and v is not None:entry=c
 elif k.startswith('port-') and v is not None:count+=1
 elif k=='irq-exit' and entry is not None:exit=c
 elif k=='cpu-rti' and exit is not None:rti=c
 elif k=='cpu-resume' and rti is not None:
  if v<=last and c>=first:samples.append((c-v,exit-entry,count//2,max(0,min(c,last)-max(v,first))))
  v=entry=exit=rti=None
assert samples
busy=[s for s in samples if s[2]]
assert busy
for i,name in ((0,'IRQ vector-to-resume'),(1,'audio handler body')):
 a=sorted(x[i] for x in busy);p95=a[math.ceil(len(a)*.95)-1]
 print(f'{name}: n={len(a)} min={a[0]} median={statistics.median(a):g} p95={p95} max={a[-1]} cycles')
span=last-first
print(f'Captured callback IRQ spans: {len(samples)}, sum {sum(x[3] for x in samples)} cycles / {span} cycles = {100*sum(x[3] for x in samples)/span:.2f}% of write interval')
print('Includes OS and other poll work in those spans, excludes pre-vector stacking, unrelated IRQs and producer cost; not total CPU usage.')

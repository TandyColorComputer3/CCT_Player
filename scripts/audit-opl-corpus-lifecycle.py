#!/usr/bin/env python3
"""Check a captured music stream followed by exactly three driver mute groups."""
import argparse
import csv
import json
import runpy
from pathlib import Path

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('track',type=Path)
p.add_argument('capture',type=Path)
a=p.parse_args()
helper=runpy.run_path(str(Path(__file__).with_name('analyze-opl-irq.py')))
_,expected,_=helper['decode'](a.track)
want=[w[:3] for w in expected]
if not want:raise SystemExit('no OPL writes')
mute=helper['MUTE']
select=None;latches={};actual=[];states={};underruns=0
with a.capture.open(newline='') as stream:
    for row in csv.DictReader(stream):
        kind=row['kind'];value=int(row['value'],16);addr=int(row['address'],16)
        if kind=='irq' and row.get('state'):
            state=row['state'];states[state]=states.get(state,0)+1
            underruns=max(underruns,int(row['under']))
        if kind=='mpi':select=value
        elif kind=='write' and select is not None and select&15==4:
            if addr in (0xff50,0xff52):latches[addr]=value
            elif addr in (0xff51,0xff53) and addr-1 in latches:
                actual.append(((addr-0xff51)//2,latches[addr-1],value))
# The capture is deliberately armed at running state, after initial mute/mode.
ok=(actual[:len(want)]==want and actual[len(want):]==mute*3 and
    underruns==0 and states.get('4',0)>0)
print(json.dumps({'source_writes':len(want),'captured_pairs':len(actual),
                  'exact_music_then_three_mutes':actual==want+mute*3,
                  'sampled_underruns':underruns,'irq_state_samples':states,
                  'pass_event_scope':ok},indent=2))
if not ok:raise SystemExit(1)

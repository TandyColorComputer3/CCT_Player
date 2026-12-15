#!/usr/bin/env python3
"""Summarize matched host CPU-cycle taps from the isolated copy probe."""
import argparse
import collections
import csv
import json
import statistics
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('capture', type=Path)
a = p.parse_args()
with (a.capture / 'cycles.csv').open(newline='') as f:
    rows = list(csv.DictReader(f))
pending = {}
spans = collections.defaultdict(list)
for row in rows:
    kind, cycle = row['kind'], int(row['cycle'])
    for start, end in [('user-call','user-return'), ('move-call','move-return'),
                       ('mask-start','mask-end')]:
        if kind == start:
            pending[start] = cycle
        elif kind == end and start in pending:
            elapsed = cycle-pending.pop(start)
            if elapsed >= 0:
                spans[start].append(elapsed)
out = {'passed_marker_observed': any(x['kind']=='passed' for x in rows),
       'failed_marker_observed': any(x['kind']=='failed' for x in rows),
       'spans_cycles': {}}
for kind, values in spans.items():
    values.sort()
    out['spans_cycles'][kind] = {'n':len(values), 'min':values[0],
                                 'median':statistics.median(values),
                                 'p95':values[int((len(values)-1)*.95)], 'max':values[-1]}
out['limitations'] = ['Counter intervals can include preemption.',
                      'Copy/validation/checksum is not an event queue or playback.',
                      'Masked interval is bounded by selected kernel instruction taps.']
print(json.dumps(out, indent=2))

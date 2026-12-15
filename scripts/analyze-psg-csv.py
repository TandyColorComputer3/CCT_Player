#!/usr/bin/env python3
"""Compare private/local YM2149 VGM writes with a host-observed MAME CSV."""
import argparse
import csv
import json
import runpy
import statistics
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('track', type=Path)
p.add_argument('capture', type=Path)
a = p.parse_args()
_, decoded = runpy.run_path(str(Path(__file__).with_name('analyze-psg-timing.py')))['read_track'](a.track, 0)
expected = decoded['writes']
want = [(x['register'], x['value']) for x in expected]
selected = None
register = None
actual = []
with a.capture.open(newline='') as f:
    for row in csv.DictReader(f):
        kind, value = row['kind'], int(row['value'], 16)
        addr = int(row['address'], 16)
        if kind == 'mpi':
            selected = value
        elif kind == 'write' and selected is not None and selected & 3 == 1:
            if addr == 0xff5e:
                register = value
            elif addr == 0xff5f and register is not None:
                actual.append((float(row['time']), register, value))
pairs = [x[1:] for x in actual]
needle = want[:min(8, len(want))]
best = (0, 0)
for i in range(len(pairs)):
    if pairs[i:i+len(needle)] != needle:
        continue
    n = 0
    while n < len(want) and i+n < len(pairs) and pairs[i+n] == want[n]:
        n += 1
    if n > best[1]:
        best = i, n
start, n = best
result = {'source_writes': len(want), 'matched_prefix': n,
          'complete_ordered': n == len(want),
          'source_seconds': decoded['samples']/44100}
if n:
    late = [(actual[start+j][0]-actual[start][0]) -
            (expected[j]['sample']-expected[0]['sample'])/44100 for j in range(n)]
    result.update(max_relative_lateness_ms=max(late)*1000,
                  median_relative_lateness_ms=statistics.median(late)*1000,
                  endpoint_drift_ms=late[-1]*1000)
print(json.dumps(result, indent=2))
if n != len(want):
    raise SystemExit(1)

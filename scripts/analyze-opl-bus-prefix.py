#!/usr/bin/env python3
"""Compare a MAME OPL bus capture with a locally supplied VGM/CCT track.

Captures must include MPI writes, ordered address/data port writes and times.
The result is an event-prefix and relative-timing check, not an audio test.
"""
import argparse
import csv
import json
import runpy
import statistics
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('track', type=Path)
parser.add_argument('capture', type=Path)
parser.add_argument('--after', type=float, default=0,
                    help='ignore bus writes before this emulated time')
args = parser.parse_args()
decode = runpy.run_path(str(Path(__file__).with_name('analyze-opl-irq.py')))['decode']
_, expected, duration = decode(args.track)
if not expected:
    raise SystemExit('track contains no OPL writes')
select = None
latches = {}
actual = []
with args.capture.open(newline='') as stream:
    for row in csv.DictReader(stream):
        kind = row['kind']
        if kind not in ('write', 'mpi'):
            continue
        address = int(row['address'], 16)
        value = int(row['value'], 16)
        if kind == 'mpi':
            select = value
        elif select is not None and select & 15 == 4:
            if address in (0xff50, 0xff52):
                latches[address] = value
            elif address in (0xff51, 0xff53) and address - 1 in latches:
                time = float(row['time'])
                if time >= args.after:
                    actual.append((time, (address - 0xff51)//2,
                                   latches[address - 1], value))
want = [v[:3] for v in expected]
sequence = [v[1:] for v in actual]
needle = want[:min(8, len(want))]
best_start, best_count = None, 0
for i in range(len(sequence)):
    if sequence[i:i+len(needle)] != needle:
        continue
    count = 0
    while count < len(want) and i+count < len(sequence) and sequence[i+count] == want[count]:
        count += 1
    if count > best_count:
        best_start, best_count = i, count
result = {'source_writes': len(want), 'matched_prefix': best_count,
          'complete_ordered': best_count == len(want), 'source_seconds': duration/44100}
if best_count:
    music = actual[best_start:best_start+best_count]
    lateness = [(out[0]-music[0][0])-(exp[3]-expected[0][3])/44100
                for out, exp in zip(music, expected)]
    ordered_lateness = sorted(lateness)
    def percentile(fraction):
        return ordered_lateness[round((len(ordered_lateness)-1)*fraction)]
    result.update(first_write=music[0][0], last_write=music[-1][0],
                  source_first_to_last_write_seconds=(expected[best_count-1][3]-expected[0][3])/44100,
                  output_first_to_last_write_seconds=music[-1][0]-music[0][0],
                  endpoint_drift_ms=1000*lateness[-1],
                  max_relative_lateness_ms=1000*max(lateness),
                  median_relative_lateness_ms=1000*statistics.median(lateness),
                  p95_relative_lateness_ms=1000*percentile(.95),
                  p99_relative_lateness_ms=1000*percentile(.99),
                  relative_late_over_1_tick=sum(x > 1/60 for x in lateness),
                  relative_lateness_origin='first matching source/output write')
print(json.dumps(result, indent=2))
if not result['complete_ordered']:
    raise SystemExit(1)

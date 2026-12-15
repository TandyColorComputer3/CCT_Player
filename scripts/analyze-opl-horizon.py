#!/usr/bin/env python3
"""Measure OPL burst windows from locally supplied music; output aggregate data only."""
import argparse
import collections
import hashlib
import json
import runpy
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('tracks', nargs='+', type=Path)
p.add_argument('--windows-ms', type=int, nargs='+', default=[1, 100, 1000, 1050, 1250, 1500, 2000])
p.add_argument('--skip-seconds', type=float, default=0,
               help='ignore earlier writes when searching for peaks')
a = p.parse_args()
decode = runpy.run_path(str(Path(__file__).with_name('analyze-opl-irq.py')))['decode']
results = []
for track in a.tracks:
    _, writes, total = decode(track)
    samples = [w[3] for w in writes if w[3] >= a.skip_seconds*44100]
    if not samples:
        continue
    timestamps = collections.Counter(samples)
    periods = {}
    for ms in a.windows_ms:
        width = ms * 44100 / 1000
        lo = 0
        best = (0, 0)
        for hi, sample in enumerate(samples):
            while lo <= hi and sample-samples[lo] >= width:
                lo += 1
            if hi-lo+1 > best[0]:
                best = (hi-lo+1, samples[lo])
        periods[str(ms)] = {'peak_events': best[0], 'start_sample': best[1]}
    results.append({'name': track.name, 'sha256': hashlib.sha256(track.read_bytes()).hexdigest(),
                    'total_events': len(writes), 'duration_samples': total,
                    'peak_simultaneous': max(timestamps.values()),
                    'peak_windows_ms': periods})
print(json.dumps({'sample_rate': 44100, 'window': 'half-open',
                  'skip_seconds': a.skip_seconds, 'tracks': results}, indent=2))

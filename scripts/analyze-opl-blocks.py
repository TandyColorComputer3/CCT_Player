#!/usr/bin/env python3
"""Analyze exact-timestamp block encoding of local tracks without writing music."""
import argparse
import hashlib
import json
import runpy
from pathlib import Path
from opl_event_blocks import HEADER, MAX_BLOCK, decode as decode_block, encode

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('tracks', nargs='+', type=Path)
p.add_argument('--windows-ms', type=int, nargs='+', default=[1000, 1050, 1250, 1500, 2000])
a = p.parse_args()
decode_track = runpy.run_path(str(Path(__file__).with_name('analyze-opl-irq.py')))['decode']
output = []
for path in a.tracks:
    _, source, samples = decode_track(path)
    events = [(sample, bank, reg, value) for bank, reg, value, sample in source]
    blocks = list(encode(events))
    restored = [event for block in blocks for event in decode_block(block)[1]]
    if restored != events:
        raise RuntimeError('codec round trip mismatch')
    windows = {}
    for ms in a.windows_ms:
        width = ms * 44.1
        lo = 0
        best = (0, 0, 0)
        for hi, event in enumerate(events):
            while lo <= hi and event[0]-events[lo][0] >= width:
                lo += 1
            if hi-lo+1 > best[0]:
                best = (hi-lo+1, lo, hi+1)
        n, low, high = best
        window_blocks = list(encode(events[low:high]))
        small_blocks = list(encode(events[low:high], max_block=64))
        windows[str(ms)] = {'events': n, 'start_sample': events[low][0],
                            'five_byte_ring_bytes': 5*n,
                            'grouped_bytes_for_this_peak_event_window': sum(map(len, window_blocks)),
                            'grouped_blocks': len(window_blocks),
                            'grouped_64_byte_bytes': sum(map(len, small_blocks)),
                            'grouped_64_byte_blocks': len(small_blocks)}
    output.append({'name':path.name, 'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
                   'events':len(events), 'source_samples':samples,
                   'blocks':len(blocks), 'bytes':sum(map(len,blocks)),
                   'min_block':min(map(len,blocks),default=0),
                   'max_block':max(map(len,blocks),default=0), 'windows':windows})
print(json.dumps({'header_bytes':HEADER.size, 'max_block_bytes':MAX_BLOCK,
                  'timestamp_rate':44100, 'tracks':output}, indent=2))

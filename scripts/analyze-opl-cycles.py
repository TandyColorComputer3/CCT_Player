#!/usr/bin/env python3
"""Summarize a Phase 4 host-tapped CPU-cycle capture (not a guest profiler)."""
import argparse
import collections
import csv
import json
import statistics
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('capture', type=Path)
p.add_argument('--clock', type=float, default=1789772,
               help='nominal counter cycles/second, for display only')
a = p.parse_args()
with (a.capture / 'events.csv').open(newline='') as f:
    events = list(csv.DictReader(f))
with (a.capture / 'instruction-context.csv').open(newline='') as f:
    contexts = list(csv.DictReader(f))
with (a.capture / 'instruction-gaps.csv').open(newline='') as f:
    gaps = list(csv.DictReader(f))
if not events or not contexts or 'cycle' not in events[0]:
    raise SystemExit('missing cycle events or context trace')
origin = next(int(e['cycle']) for e in events if e['kind'] == 'start')

def seconds(cycle):
    return (int(cycle) - origin) / a.clock

def stats(values):
    values = sorted(values)
    if not values:
        return None
    return {'n': len(values), 'min': values[0], 'median': statistics.median(values),
            'p95': values[int((len(values)-1)*.95)], 'max': values[-1]}

pending = {}
spans = collections.defaultdict(list)
starts = {'user-call': 'user-return', 'user-pair-call': 'user-pair-return',
          'lock-entry': 'lock-exit', 'irq': 'irq-exit'}
for e in events:
    kind, cycle = e['kind'], int(e['cycle'])
    if kind in starts:
        pending[kind] = cycle
    for begin, end in starts.items():
        if kind == end and begin in pending:
            elapsed = cycle - pending.pop(begin)
            if elapsed >= 0:
                suffix = ':' + str(int(e['value'], 16)) if begin == 'user-pair-call' else ''
                spans[begin + suffix].append(elapsed)

bins = []
for tenth in range(20, 35):
    lo = origin + int(tenth * a.clock / 10)
    hi = origin + int((tenth + 1) * a.clock / 10)
    counts = collections.Counter(e['kind'] for e in events if lo <= int(e['cycle']) < hi)
    sample = next((r for r in contexts if int(r['cycle']) >= lo), None)
    bins.append({'second': tenth / 10, 'published': counts['lock-exit'],
                 'consumed': counts['consume'], 'audio_irq_entries': counts['irq'],
                 'first_sampled_queue': int(sample['queue']) if sample else None})

lo, hi = origin + int(2 * a.clock), origin + int(3.5 * a.clock)
categories = collections.Counter()
for row, following in zip(contexts, contexts[1:]):
    n = max(0, min(hi, int(following['cycle'])) - max(lo, int(row['cycle'])))
    key = '/'.join((row['pid'], row['task'], row.get('region', 'unknown'), row['mask']))
    categories[key] += n
result = {'first_irq_cycle': origin, 'counter_hz_assumption': a.clock,
          'instruction_trace_first_cycle': int(contexts[0]['cycle']),
          'instruction_trace_last_cycle': int(contexts[-1]['cycle']),
          'spans_cycles': {k: stats(v) for k, v in sorted(spans.items())},
          'timeline_100ms': bins,
          'context_cycles_2_to_3_5': dict(categories.most_common()),
          'fetch_gaps_over_1000_cycles': len(gaps),
          'notes': ['Span cycles include any intervening preemption.',
                    'Context categories include interrupt and wait time unless separately excluded.',
                    'Queue values are snapshots, not continuous occupancy.',
                    'Last producer gap may be right-censored by trace end.']}
print(json.dumps(result, indent=2))

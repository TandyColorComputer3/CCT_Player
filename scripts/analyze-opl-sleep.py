#!/usr/bin/env python3
"""Summarize observed producer sleeps and transfer costs from Phase 5 CSVs."""
import argparse
import collections
import csv
import json
import statistics
from pathlib import Path

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('capture', type=Path)
p.add_argument('--clock', type=float, default=1789772)
a = p.parse_args()
with (a.capture / 'events.csv').open(newline='') as f:
    events = list(csv.DictReader(f))
with (a.capture / 'sleep-events.csv').open(newline='') as f:
    sleeps = list(csv.DictReader(f))
origin = next(int(e['cycle']) for e in events if e['kind'] == 'start')
pending = {}
pairs = []
for row in sleeps:
    kind, cycle = row['kind'], int(row['cycle'])
    if kind.endswith('-call'):
        pending[kind[:-5]] = row
    elif kind.endswith('-return') and kind[:-7] in pending:
        start = pending.pop(kind[:-7])
        pairs.append({'kind': kind[:-7], 'start_cycle': int(start['cycle']),
                      'end_cycle': cycle, 'elapsed_cycles': cycle-int(start['cycle']),
                      'requested_ticks': int(start['x']), 'queue_at_entry': int(start['queue']),
                      'free_at_entry': int(start['free']),
                      'pending_signal_at_entry': int(start['signal']),
                      'pending_signal_at_return': int(row['signal'])})
open_calls = list(pending.values())
transfers = collections.defaultdict(list)
call = None
for row in events:
    if row['kind'] == 'producer-set-call':
        call = int(row['cycle'])
    elif row['kind'] == 'producer-set-return' and call is not None:
        error = bool(int(row['value'], 16) & 1)
        transfers['error' if error else 'accepted'].append(int(row['cycle'])-call)
        call = None
def stats(xs):
    xs = sorted(xs)
    return None if not xs else {'count': len(xs), 'median': statistics.median(xs),
                                'p95': xs[int((len(xs)-1)*.95)], 'max': xs[-1]}
longest = sorted(pairs, key=lambda x:x['elapsed_cycles'], reverse=True)[:10]
for row in longest:
    row['start_relative_seconds'] = (row['start_cycle']-origin)/a.clock
    row['end_relative_seconds'] = (row['end_cycle']-origin)/a.clock
out = {'first_irq_cycle': origin,
       'sleep_calls_by_kind_and_ticks': dict(collections.Counter(f"{r['kind']}:{r['x']}" for r in sleeps if r['kind'].endswith('-call'))),
       'sleep_pairs': len(pairs), 'unreturned_calls_observed': len(open_calls),
       'sleep_calls_with_positive_free_snapshot': sum(int(r['free']) > 0 for r in sleeps if r['kind'].endswith('-call')),
       'sampled_nonzero_pending_signal': sum(int(r['signal']) != 0 for r in sleeps),
       'longest_sleep_spans': longest,
       'producer_setstat_span_cycles': {k:stats(v) for k,v in transfers.items()},
       'independent_progress_relative_seconds': [(int(e['cycle'])-origin)/a.clock for e in events if e['kind']=='silent-progress'],
       'notes': ['Call/return spans include scheduling and interruption.',
                 'Signal and queue fields are snapshots, not full transition traces.',
                 'User taps begin only after the matching producer is discovered.']}
print(json.dumps(out, indent=2))

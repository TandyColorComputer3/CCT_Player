#!/usr/bin/env python3
"""Check and summarize read-only cycle trace of the fixed synthetic fixture."""
import csv
import statistics
import sys

rows = list(csv.DictReader(open(sys.argv[1], newline="")))
assert any(r['kind'] == 'passed' for r in rows), 'missing pass marker'
for r in rows:
    if r['count']:
        assert 0 <= int(r['count']) <= 4
        assert 0 <= int(r['head']) < 4 and 0 <= int(r['tail']) < 4
    if r['errors']:
        assert int(r['errors']) == 0
expected = list(range(8)) + [9]  # 8 was intentionally cancelled.
seen = []
for r in rows:
    if r['kind'] != 'consume':
        continue
    b = bytes.fromhex(r['block'])
    seq = int.from_bytes(b[2:4], 'big')
    assert b[:2] == b'E7' and b[4:12] == seq.to_bytes(8, 'big')
    assert b[12:19] == bytes([2, 0, 0x20, seq, 1, 0x80, seq])
    seen.append(seq)
assert seen == expected, (seen, expected)
for start, end in [('copy-call','copy-return'), ('mask-start','mask-end'),
                   ('publish-begin','publish-end'), ('publish-masked','publish-restored'),
                   ('irq','irq-exit')]:
    active = []
    durations = []
    for r in rows:
        if r['kind'] == start:
            active.append(int(r['cycle']))
        elif r['kind'] == end:
            assert active, (start, end)
            durations.append(int(r['cycle']) - active.pop())
    assert not active and durations
    print(f'{start}: n={len(durations)} cycles min/median/max='
          f'{min(durations)}/{statistics.median(durations):g}/{max(durations)}')
in_copy = False
overlap = 0
for r in rows:
    if r['kind'] == 'copy-call': in_copy = True
    if r['kind'] == 'irq' and in_copy: overlap += 1
    if r['kind'] == 'copy-return': in_copy = False
print('consumed sequences:', seen, '; IRQs observed inside F$Move:', overlap)
print('status: fixture PASS; this does not prove all interleavings or audio timing')

#!/usr/bin/env python3
"""Check observed canaries, ordered fixture and unpublished-slot exclusion."""
import csv, sys
rows=list(csv.DictReader(open(sys.argv[1],newline='')))
assert any(r['kind']=='passed' for r in rows)
checks=[r for r in rows if r['canary']]
assert checks and all(r['canary']=='a55aa55aa55aa55aa55aa55aa55aa55a' for r in checks)
pending=False; irq=removed=0; sequences=[]
for r in rows:
    k=r['kind']
    if k=='copy-return': pending=True
    if pending and k=='irq': irq+=1
    if k=='consume':
        sequences.append(int(r['block'][4:8],16))
        if pending:
            removed+=1
            assert int(r['x']) != int(r['u'],16)+0x4b+int(r['tail'])*64
    if k in ('publish-begin','submit-return'):pending=False
assert sequences==list(range(8))+[9] and irq and removed
print(f'PASS: {len(checks)} canary observations; {irq} IRQs, {removed} prior-record removals, sequence {sequences}')

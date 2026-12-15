#!/usr/bin/env python3
"""Check IRQ removal never reads the unpublished tail during widened window."""
import csv, sys
rows=list(csv.DictReader(open(sys.argv[1],newline='')))
assert any(r['kind']=='passed' for r in rows)
pending=False; irqs=removed=0
for r in rows:
    kind=r['kind']
    if kind=='copy-return': pending=True
    if pending and kind=='irq': irqs+=1
    if pending and kind=='consume':
        removed+=1
        driver_u=int(r['u'],16)
        tail=int(r['tail'])
        assert int(r['x']) != driver_u+0x43+tail*64, 'read unpublished slot'
    if kind in ('publish-begin','submit-return'): pending=False
assert irqs and removed, (irqs,removed)
print(f'PASS: {irqs} IRQs and {removed} removals between copy return and publication; no unpublished slot read')

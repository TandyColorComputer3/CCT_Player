#!/usr/bin/env python3
"""Check independent user-process opcode executions during observed audio I/O."""
import csv, sys
r=list(csv.DictReader(open(sys.argv[1],newline='')))
p=[int(x['cycle']) for x in r if x['kind'].startswith('port-')]
s=[int(x['cycle']) for x in r if x['kind']=='silent-progress']
assert p and s and any(p[0]<=t<=p[-1] for t in s)
near=[round((x-p[0])/1789772,3) for x in s if p[0]-2*1789772 < x < p[-1]+2*1789772]
print(f'PASS: {sum(p[0]<=t<=p[-1] for t in s)} independent progress ticks while observed writes spanned {(p[-1]-p[0])/1789772:.3f}s')
print(f'Nearby ticks relative to first write, seconds: {near}')
print('No inference about interactive GShell, disk I/O, producer scheduling, or longer loads.')

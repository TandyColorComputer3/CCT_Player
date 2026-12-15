#!/usr/bin/env python3
"""Verify alternating benign OPL traffic and report directly observed cycles."""
import csv, statistics, sys
rows=list(csv.DictReader(open(sys.argv[1], newline='')))
assert any(r['kind']=='passed' for r in rows), 'guest did not pass'
def spans(start,end):
    current=None; result=[]
    for r in rows:
        if r['kind']==start: current=int(r['cycle'])
        if r['kind']==end and current is not None:
            result.append(int(r['cycle'])-current); current=None
    return result
def show(name,v):
    assert v, name
    v=sorted(v); p95=v[(95*len(v)+99)//100-1]
    print(f'{name}: n={len(v)} min={v[0]} median={statistics.median(v):g} p95={p95} max={v[-1]} cycles')
show('IRQ entry to last instruction',spans('irq','irq-exit'))
show('bank 0 routine entry through return',spans('bank0','write-return'))
show('bank 1 routine entry through return',spans('bank1','write-return'))
ports=[r for r in rows if r['kind'].startswith('port-')]
services=sum(r['kind']=='irq' for r in rows)
assert services >= 80 and len(ports)==services*24, (services, len(ports))
for i in range(0,len(ports),2):
    address, data=ports[i:i+2]
    bank=(i//2)%2
    assert address['kind']==('port-ff52-20' if bank else 'port-ff50-20')
    assert data['kind']==('port-ff53-00' if bank else 'port-ff51-00')
show('address to data', [int(ports[i+1]['cycle'])-int(ports[i]['cycle']) for i in range(0,len(ports),2)])
show('data to next address', [int(ports[i+1]['cycle'])-int(ports[i]['cycle']) for i in range(1,len(ports)-1,2)])
print(f'PASS: {services} captured services, {services*12} ordered synthetic writes; no deadline or responsiveness claim')

#!/usr/bin/env python3
"""Validate passive MAME evidence; sampled/observed is not exhaustive."""
import argparse,collections,csv,statistics
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('directory',type=Path);p.add_argument('--boot',action='store_true');a=p.parse_args()
d=a.directory
writes=list(csv.DictReader((d/'writes.csv').open(newline='')))
if a.boot:
    timer=[x for x in writes if x['address'] in ('ff94','ff95')]
    assert [(x['address'],x['value'],x['pc_after'],x['pc_bytes']) for x in timer]==[
        ('ff94','09','2668','4a5feea1ef8b'),('ff95','00','2668','4a5feea1ef8b')]
    page=(d/'writer-page.bin').read_bytes();i=0x606
    size=int.from_bytes(page[i+2:i+4],'big')
    assert page[i:i+2]==b'\x87\xcd' and size==298 and page[i+size-3:i+size].hex()=='8e4840'
    print('PASS: observed REL 8E4840 initial timer write $0900; early-boot coverage is limited')
else:
    states=list(csv.DictReader((d/'states.csv').open(newline='')))
    mods=list(csv.DictReader((d/'modules.csv').open(newline='')))
    expected={'KrnP2':'ca0aeb','VTIO':'156c70','JoyDrv':'10df89','CoWin':'3c70c2','CoVDG':'2cc4e7','Clock':'972b38','Clock2':'6cf198'}
    for moment in (min(float(x['seconds']) for x in mods),max(float(x['seconds']) for x in mods)):
        found={x['name']:x['crc'] for x in mods if float(x['seconds'])==moment}
        assert all(found.get(k)==v for k,v in expected.items()),found
    assert len(states)>=60
    assert all(x['hw94']=='09' and x['hw95']=='00' and x['timer_value']=='2306' for x in states)
    assert all(not(int(x['hw92'],16)&0x20) and not(int(x['hw93'],16)&0x20) for x in states)
    observed=collections.Counter(x['address'] for x in writes)
    positive=[float(x['seconds']) for x in writes if x['address']=='ff92']
    assert len(positive)>5000
    gap=max(y-x for x,y in zip(positive,positive[1:]))
    for address in ('ff94','ff95','ff93','ff91'):
        label = 'timer-select changes only' if address=='ff91' else 'all captured writes'
        print(f'{address}: {observed[address]} observed after tap installation ({label})')
    flips=list(csv.DictReader((d/'blink.csv').open(newline='')))
    times=[float(x['seconds']) for x in flips if float(x['seconds'])>=30]
    spans=[y-x for x,y in zip(times,times[1:])]
    print(f'PASS: {len(states)} sampled timer/enable states; {len(positive)} clock-control writes, max observed gap {gap:.3f}s')
    print(f'Frame-sampled blink transition spacing min/median/max {min(spans):.3f}/{statistics.median(spans):.3f}/{max(spans):.3f}s')
    print('No map-change notifier: unsampled states and unobserved writes remain unknown; no timer ownership inferred.')

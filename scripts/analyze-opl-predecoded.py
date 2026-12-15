#!/usr/bin/env python3
"""Compare a private predecoded prefix with a host-observed OPL bus CSV."""
import argparse
import csv
import json
import statistics
import struct
from pathlib import Path
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('records',type=Path);p.add_argument('capture',type=Path)
a=p.parse_args();data=a.records.read_bytes()
if len(data)<2:raise SystemExit('short record file')
count=struct.unpack_from('>H',data)[0]
if len(data)!=2+count*5:raise SystemExit('wrong record length')
expected=[struct.unpack_from('>HBBB',data,2+i*5) for i in range(count)]
wanted=[(b,r,v) for t,b,r,v in expected if b in (0,1)]
times=[t/60 for t,b,r,v in expected if b in (0,1)]
select=None;latches={};actual=[];irq=[];under=0
with a.capture.open(newline='') as f:
 for row in csv.DictReader(f):
  kind=row['kind'];v=int(row['value'],16);addr=int(row['address'],16)
  if kind=='irq' and row.get('state'):
   irq.append(row);under=max(under,int(row['under']))
  if kind=='mpi':select=v
  elif kind=='write' and select is not None and select&15==4:
   if addr in (0xff50,0xff52):latches[addr]=v
   elif addr in (0xff51,0xff53) and addr-1 in latches:actual.append((float(row['time']),(addr-0xff51)//2,latches[addr-1],v))
pairs=[x[1:] for x in actual];indices=[i for i in range(len(pairs)) if pairs[i:i+8]==wanted[:8]]
best=(0,0)
for i in indices:
 n=0
 while n<len(wanted) and i+n<len(pairs) and pairs[i+n]==wanted[n]:n+=1
 if n>best[1]:best=(i,n)
i,n=best
result={'expected_writes':len(wanted),'matched_prefix':n,'complete_ordered':n==len(wanted),'sampled_underruns':under,'sampled_complete':any(x['state']=='2' for x in irq)}
if n:
 raw_late=[(actual[i+j][0]-actual[i][0])-(times[j]-times[0]) for j in range(n)]
 late=sorted(raw_late)
 result.update(max_relative_lateness_ms=1000*max(late),mean_relative_lateness_ms=1000*statistics.mean(late),p95_relative_lateness_ms=1000*late[round((n-1)*.95)],median_relative_lateness_ms=1000*statistics.median(late),endpoint_drift_ms=1000*raw_late[-1])
print(json.dumps(result,indent=2))
if not result['complete_ordered'] or under:raise SystemExit(1)

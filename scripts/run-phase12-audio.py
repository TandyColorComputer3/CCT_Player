#!/usr/bin/env python3
"""Render source/reconstructed events through separate bundled ymfm chips."""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from coco_opl_format import NO_LOOP,decode,parse_vgm
p=argparse.ArgumentParser();p.add_argument('tracks',nargs='+',type=Path);p.add_argument('--c12-dir',required=True,type=Path);p.add_argument('--renderer',required=True,type=Path);p.add_argument('--one-loop',action='store_true');a=p.parse_args()
def write(path,s):
 with path.open('wb') as f:
  f.write(struct.pack('<4sIQQ',b'EVT1',s['clock'],s['total'],len(s['events'])))
  for e in s['events']:f.write(struct.pack('<QBBB',*e))
for track in sorted(a.tracks):
 orig=parse_vgm(track);trans=decode((a.c12_dir/(track.stem+'.c12')).read_bytes())
 assert all(orig[k]==trans[k] for k in ('clock','total','events','loop_index','loop_sample'))
 if a.one_loop:
  if orig['loop_index']==NO_LOOP:continue
  for s in (orig,trans):
   duration=s['total']-s['loop_sample']
   if duration<=0:raise ValueError('non-progressing loop')
   s['events']=s['events']+[(t+duration,b,r,v) for t,b,r,v in s['events'][s['loop_index']:]]
   s['total']+=duration
 with tempfile.TemporaryDirectory(prefix='phase12-',dir='/private/tmp') as d:
  x,y=Path(d)/'source.evt',Path(d)/'trans.evt';write(x,orig);write(y,trans)
  result=subprocess.run([str(a.renderer),str(x),str(y)],capture_output=True,text=True,check=True)
  data=json.loads(result.stdout);data.update(track=track.name,source_sha256=hashlib.sha256(track.read_bytes()).hexdigest(),ordered_events=len(orig['events']),loop_marker_equal=True,track_samples_equal=True,rendered_one_loop=a.one_loop)
  print(json.dumps(data),flush=True)

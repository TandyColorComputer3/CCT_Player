#!/usr/bin/env python3
"""Run private OPL corpus on isolated, already-copied MAME media (not original media)."""
import argparse
import hashlib
import json
import math
import os
import subprocess
import sys
from pathlib import Path

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--lab',type=Path,required=True,help='directory containing boot.dsk, baseline.dsk, eou.vhd, tracks.vhd and roms')
p.add_argument('--mame',type=Path,required=True)
p.add_argument('--corpus',type=Path,required=True,help='private host directory with same VGM files as /h1/vgm/doom')
p.add_argument('--output',type=Path,required=True,help='new output directory; must not already exist')
p.add_argument('--rompath',required=True)
a=p.parse_args()
root=Path(__file__).resolve().parent.parent
lab=a.lab.resolve(); output=a.output.resolve()
if output.exists():p.error('output exists; choose a fresh directory')
for n in ('boot.dsk','baseline.dsk','eou.vhd','tracks.vhd'):
    if not (lab/n).is_file():p.error('missing isolated lab media: '+n)
if not a.mame.is_file():p.error('missing MAME binary')
if not a.corpus.is_dir():p.error('missing corpus')
output.mkdir(parents=True)
tracks=sorted(a.corpus.glob('*.vgm'))
if not tracks: p.error('no VGM tracks')
profile=subprocess.run([sys.executable,str(root/'scripts/analyze-opl-workload.py'),*(str(x) for x in tracks)],capture_output=True,text=True)
if profile.returncode: raise SystemExit('track decoding failed: '+profile.stderr+' '+profile.stdout)
items=json.loads(profile.stdout)['tracks'];(output/'workload.json').write_text(profile.stdout)
results=[]
for source,meta in zip(tracks,items):
    dest=output/source.stem;dest.mkdir()
    env=os.environ.copy();env.update(SDL_VIDEODRIVER='dummy',OPL_CAPTURE_DIR=str(dest),
       OPL_CAPTURE_TRACK='/h1/vgm/doom/'+source.name,OPL_CAPTURE_GSHELL='0',
       OPL_CAPTURE_SECONDS=str(math.ceil(meta['source_seconds']+30)))
    cmd=[str(a.mame),'coco3h','-ramsize','2M','-ext','megamini','-ext:megamini:slot4','fdc',
         '-flop1',str(lab/'boot.dsk'),'-flop2',str(lab/'baseline.dsk'),'-hard1',str(lab/'eou.vhd'),
         '-hard2',str(lab/'tracks.vhd'),'-rompath',a.rompath,'-cfg_directory',str(dest/'cfg'),
         '-nvram_directory',str(dest/'nvram'),'-video','none','-sound','none','-skip_gameinfo',
         '-nothrottle','-autoboot_script',str(root/'mame/opl-gshell-capture.lua'),'-autoboot_delay','0',
         '-seconds_to_run',str(math.ceil(meta['source_seconds']+190))]
    run=subprocess.run(cmd,env=env,capture_output=True,text=True,timeout=300)
    (dest/'mame.log').write_text(run.stdout+run.stderr)
    cap=dest/'events.csv'
    if cap.exists():
        check=subprocess.run([sys.executable,str(root/'scripts/analyze-opl-bus-prefix.py'),str(source),str(cap)],capture_output=True,text=True)
        try: report=json.loads(check.stdout)
        except json.JSONDecodeError: report={'analysis_error':check.stderr}
    else: report={'analysis_error':'capture missing'}
    report.update(track=source.name,mame_exit=run.returncode,sha256=meta['sha256'])
    results.append(report);(output/'results.json').write_text(json.dumps(results,indent=2)+'\n')
    print(source.name, 'PASS' if report.get('complete_ordered') and run.returncode==0 else 'FAIL',flush=True)


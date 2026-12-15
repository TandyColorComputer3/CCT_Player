#!/usr/bin/env python3
"""Build a deadline-aware, prepaid-cycle diagnostic from local Phase 9 input.

Budget is a conservative *accounting model*, not a hardware cycle timer or a
proven worst-case bound. The driver is isolated and the event fixture is
private. No kernel, vector, timer, queue or production source changes.
"""
from pathlib import Path
import subprocess, sys
assert len(sys.argv)==2
subprocess.run(['python3','scripts/build-phase9-window.py',sys.argv[1],'--cap','12'],check=True)
s=Path('build/phase9/window-12.asm').read_text()
assert s.count('        ldy #12\nEventLoop\n')==1
s=s.replace('        ldy #12\nEventLoop\n','''        * Reserve 500 cycles of the 3000-cycle model budget for fixed
        * work; precharge 175 cycles for each event before processing.
        * IRQ context, Y is saved/restored. This is a research estimate;
        * it is not an independently validated worst-case time bound.
        ldy #2500
EventLoop
        cmpy #175
        blo ServiceEnd
''')
assert s.count('        leay -1,y\n        bne EventLoop')==1
s=s.replace('        leay -1,y\n        bne EventLoop','        leay -175,y\n        bra EventLoop')
Path('build/phase10').mkdir(parents=True,exist_ok=True)
Path('build/phase10/adaptive.asm').write_text(s)

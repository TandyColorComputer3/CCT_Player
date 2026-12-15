#!/usr/bin/env python3
"""Diagnostic queue with bounded delay and owned canaries; no production edits."""
from pathlib import Path
import subprocess
subprocess.run(['python3','scripts/build-phase8-delayed-queue.py'],check=True)
p=Path('build/phase8/delayed-driver.asm')
s=p.read_text()
old='Slots   rmb 4*64\nMemSize equ .'
new='GuardBefore rmb 8\nSlots   rmb 4*64\nGuardAfter rmb 8\nMemSize equ .'
assert s.count(old)==1
s=s.replace(old,new)
old='Init    clr IRQInstalled,u'
new='''Init    ldd #$a55a
        std GuardBefore,u
        std GuardBefore+2,u
        std GuardBefore+4,u
        std GuardBefore+6,u
        std GuardAfter,u
        std GuardAfter+2,u
        std GuardAfter+4,u
        std GuardAfter+6,u
        clr IRQInstalled,u'''
assert s.count(old)==1
s=s.replace(old,new)
Path('build/phase9').mkdir(parents=True,exist_ok=True)
Path('build/phase9/guard-driver.asm').write_text(s)

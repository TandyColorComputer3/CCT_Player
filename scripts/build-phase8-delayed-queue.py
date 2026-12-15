#!/usr/bin/env python3
"""Make a timing-stretched copy; never change the Phase 7 source or binary."""
from pathlib import Path
src=Path('tools/rolling-block-driver.asm').read_text()
old='        puls x\n        bcs CopyFailed\n        bsr Validate'
new='''        puls x
        * Test-only widening with interrupts enabled, not a production design.
        * Preserve the F$Move carry result, caller D and Y during this loop.
        pshs cc,d,y
        ldy #8000
Phase8Delay
        leay -1,y
        bne Phase8Delay
        puls cc,d,y
        bcs CopyFailed
        bsr Validate'''
assert src.count(old)==1
src=src.replace(old,new).replace('        bhs InvalidResult','        lbhs InvalidResult')
Path('build/phase8').mkdir(parents=True,exist_ok=True)
Path('build/phase8/delayed-driver.asm').write_text(src)

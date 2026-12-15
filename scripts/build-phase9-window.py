#!/usr/bin/env python3
"""Generate a private, predecoded 1.5 s 60-Hz deadline replay diagnostic."""
import argparse,runpy
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('vgm',type=Path);p.add_argument('--cap',type=int,choices=(12,24),required=True);a=p.parse_args()
decode=runpy.run_path('scripts/analyze-opl-irq.py')['decode'];_,writes,_=decode(a.vgm)
events=[w for w in writes if 0<=w[3]<66150];assert events and events[0][3]==0
s=Path('tools/opl-consumer-bench.asm').read_text().replace('Services rmb 2','Services rmb 2\nIndex   rmb 2\nTick    rmb 1')
s=s.replace('        clr Services+1,u\n','        clr Services+1,u\n        clr Index,u\n        clr Index+1,u\n        clr Tick,u\n')
start=s.index('IRQ     lda #$80');end=s.index('IRQDone clrb',start)
new='''IRQ     lda #$80
        sta Packet+Vi.Stat,u
        tst Enabled,u
        beq IRQDone
        pshs y
        ldd Index,u
        cmpd #EVENT_COUNT
        bhs ServiceEnd
        lslb
        rola
        lslb
        rola
        leax Events,pcr
        leax d,x
        ldy #EVENT_CAP
EventLoop
        lda ,x
        cmpa Tick,u
        bhi ServiceEnd
        leax 1,x
        tst ,x+
        bne EventBank1
        ldd ,x++
        lbsr Bank0
        bra EventNext
EventBank1
        ldd ,x++
        lbsr BankOne
EventNext
        ldd Index,u
        addd #1
        std Index,u
        cmpd #EVENT_COUNT
        bhs ServiceEnd
        leay -1,y
        bne EventLoop
ServiceEnd
        inc Tick,u
        ldd Services,u
        addd #1
        std Services,u
        puls y
'''.replace('EVENT_COUNT',str(len(events))).replace('EVENT_CAP',str(a.cap))
s=s[:start]+new+s[end:]
start=s.index('Bank0   pshs cc,d');end=s.index('        emod',start)
s=s[:start]+"        include 'tools/opl-paced-write.inc'\n"+s[end:]
insert='Events\n'+''.join('        fcb $%02x,$%02x,$%02x,$%02x\n'%((sample+734)//735,b,r,v) for b,r,v,sample in events)
s=s.replace('        emod\nEnd     equ *',insert+'        emod\nEnd     equ *')
out=Path('build/phase9');out.mkdir(parents=True,exist_ok=True)
(out/f'window-{a.cap}.asm').write_text(s)
print(f'{len(events)} events, due tick rounded up, cap={a.cap}')

* Independent Phase 8 timing probe. User context; opens /ob, enables 12-write
* synthetic IRQ service for 120 OS ticks, verifies at least 80 callbacks,
* disables and closes. No player, music file, queue or blocking in IRQ.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Path    rmb 1
MemSize equ .
Name    fcs 'obtest'
        fcb 1
Device  fcc '/ob'
        fcb 13
Start   leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        bcs Fail
        sta Path,u
        ldb #$81
        os9 I$SetStt
        bcs FailClose
        ldx #120
        os9 F$Sleep
        bcs FailClose
        lda Path,u
        ldb #$82
        os9 I$SetStt
        bcs FailClose
        lda Path,u
        ldb #$80
        os9 I$GetStt
        bcs FailClose
        cmpx #80
        blo FailClose
        lda Path,u
        os9 I$Close
        bcs Fail
Pass    clrb
        os9 F$Exit
FailClose
        lda Path,u
        os9 I$Close
Fail    ldb #1
        os9 F$Exit
        emod
End     equ *

* User-state resource probe: leave /roll open and enabled, then F$Exit.
* Host test starts a second opener after this marker to check normal process
* termination closes the final path. This is not an asynchronous kill test.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Path    rmb 1
MemSize equ .
Name    fcs 'exitprobe'
        fcb 1
Device  fcc '/roll'
        fcb 13
Start   leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        bcs Fail
        sta Path,u
        ldb #$81
        os9 I$SetStt
        bcs Fail
        ldx #60
        os9 F$Sleep
        bcs Fail
ExitOpen clrb
        os9 F$Exit
Fail    ldb #1
        os9 F$Exit
        emod
End     equ *

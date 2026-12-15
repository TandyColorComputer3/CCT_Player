* Phase 8 normal path-ownership test, user state. No concurrent processes.
* Distinct open must fail busy. I$Dup shares a path descriptor; closing the
* original must not close the duplicate. After last close, reopen must work.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Original rmb 1
Duplicate rmb 1
MemSize equ .
Name    fcs 'ownprobe'
        fcb 1
Device  fcc '/roll'
        fcb 13
Start   leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        bcs Fail
        sta Original,u
        leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        bcc Fail
        cmpb #E$DevBsy
        bne Fail
        lda Original,u
        os9 I$Dup
        bcs Fail
        sta Duplicate,u
        lda Original,u
        os9 I$Close
        bcs Fail
        lda Duplicate,u
        ldb #$80
        os9 I$GetStt
        bcs Fail
        cmpx #0
        bne Fail
        cmpy #0
        bne Fail
        lda Duplicate,u
        os9 I$Close
        bcs Fail
        leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        bcs Fail
        os9 I$Close
        bcs Fail
Pass    clrb
        os9 F$Exit
Fail    ldb #1
        os9 F$Exit
        emod
End     equ *

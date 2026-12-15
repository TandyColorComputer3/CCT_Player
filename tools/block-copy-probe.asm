* User-state synthetic transport test, no music and no audio hardware.
* Buffer contains 0..63; successful copy returns length 64 and sum $E0.
* Also exercises zero length, >64 and wrapped pointer rejection. Failures
* exit nonzero; Close always follows a successful open. D/X/Y/CC scratch;
* U is process-local storage. No IRQ masks, direct MMU access or OS privileged
* calls. Host checks Passed/Failed taps and caller/driver/F$Move cycle spans.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Path    rmb 1
Buffer  rmb 64
Counter rmb 1
MemSize equ .
Name    fcs 'blockprobe'
        fcb 1
Device  fcc '/bcp'
        fcb 13
Start   leax Buffer,u
        clrb
Fill    stb ,x+
        incb
        cmpb #64
        blo Fill
        leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        lbcs Failed
        sta Path,u
        lda #100
        sta Counter,u
Again   leax Buffer,u
        ldy #64
        lda Path,u
        ldb #$80
UserCopyCall
        os9 I$SetStt
UserCopyReturn
        bcs FailClose
        cmpx #64
        bne FailClose
        cmpy #$00e0
        bne FailClose
        dec Counter,u
        bne Again
        * Check every scratch byte in order through the probe's readback
        * GetStat. This is separate from the measured transfer loop.
        clr Counter,u
Verify  clra
        ldb Counter,u
        tfr d,x
        lda Path,u
        ldb #$81
        os9 I$GetStt
        bcs FailClose
        tfr y,d
        tsta
        bne FailClose
        cmpb Counter,u
        bne FailClose
        inc Counter,u
        lda Counter,u
        cmpa #64
        blo Verify
        leax Buffer,u
        ldy #0
        bsr ExpectInvalid
        bcs FailClose
        leax Buffer,u
        ldy #65
        bsr ExpectInvalid
        bcs FailClose
        ldx #$fff0
        ldy #64
        bsr ExpectInvalid
        bcs FailClose
        lda Path,u
        os9 I$Close
        bcs Failed
Passed  clrb
        os9 F$Exit
ExpectInvalid
        lda Path,u
        ldb #$80
        os9 I$SetStt
        bcc InvalidUnexpected
        cmpb #E$BMode
        bne InvalidUnexpected
        andcc #$fe
        rts
InvalidUnexpected
        orcc #1
        rts
FailClose
        lda Path,u
        os9 I$Close
Failed  ldb #1
        os9 F$Exit
        emod
End     equ *

* Exploratory passive timer sample; 6309 OS-9 user process.
* Each short masked section saves/restores the full selector and CC. Guard
* requires mask=0 and feature bits 6/7 clear before undocumented-semantics
* reads of FF41, FF43 and FF44. Never accesses FF45 or writes timer state.
* Timer and status read side effects are unspecified by the board manual.
* No OS call runs masked; F$Sleep requests 60 ticks between two samples.
* U is private data; X/D/CC clobbered. I/O errors exit through F$Exit.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Saved   rmb 1
Mask    rmb 1
Feature rmb 1
Status  rmb 1
TimerHi rmb 1
TimerLo rmb 1
Count   rmb 1
Buf     rmb 43
MemSize equ .
Name    fcs 'mmtimer'
        fcb 1
Template fcc 'SEL=00 MASK=00 FEAT=00 IRQ=00 TIMER=0000'
        fcb 13
Tlen    equ *-Template
Refused fcc 'ABORT: MASK OR TIMER/IRQ ENABLED'
        fcb 13
Rlen    equ *-Refused
Start   lda #2
        sta Count,u
Again   pshs cc
        orcc #$50
        lda >$ff7f
        sta Saved,u
        anda #$f0
        ora #$0f
        sta >$ff7f
        lda >$ff40
        sta Mask,u
        lda >$ff42
        sta Feature,u
        tst Mask,u
        bne Unsafe
        bita #$c0
        bne Unsafe
        lda >$ff41
        sta Status,u
        lda >$ff43
        sta TimerHi,u
        lda >$ff44
        sta TimerLo,u
        lda Saved,u
        sta >$ff7f
        puls cc
        leax Template,pcr
        leay Buf,u
        ldb #Tlen
Copy    lda ,x+
        sta ,y+
        decb
        bne Copy
        leax Buf+4,u
        lda Saved,u
        bsr HexByte
        leax Buf+12,u
        lda Mask,u
        bsr HexByte
        leax Buf+20,u
        lda Feature,u
        bsr HexByte
        leax Buf+27,u
        lda Status,u
        bsr HexByte
        leax Buf+36,u
        lda TimerHi,u
        bsr HexByte
        lda TimerLo,u
        bsr HexByte
        lda #1
        leax Buf,u
        ldy #Tlen
        os9 I$WritLn
        bcs Failed
        dec Count,u
        beq Done
        ldx #60
        os9 F$Sleep
        bcs Failed
        lbra Again
Unsafe  lda Saved,u
        sta >$ff7f
        puls cc
        lda #1
        leax Refused,pcr
        ldy #Rlen
        os9 I$WritLn
        bcs Failed
Done    clrb
        os9 F$Exit
Failed  os9 F$Exit
* A byte in; X output pointer; A/CC clobbered, X advances two.
HexByte pshs a
        lsra
        lsra
        lsra
        lsra
        bsr Nibble
        sta ,x+
        puls a
        anda #$0f
        bsr Nibble
        sta ,x+
        rts
Nibble  cmpa #10
        blo Digit
        adda #7
Digit   adda #'0
        rts
        emod
End     equ *

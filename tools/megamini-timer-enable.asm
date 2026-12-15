* Exploratory Mega Mini timer enable probe, OS-9 user process.
* Preconditions: exclusive fresh boot, FF40=0 and FF42 bits 6/7 clear.
* Saves full selector and CC; only changes FF42 bit 6, preserving other bits.
* Selects virtual slot 16 with IRQ/FIRQ masked, captures baseline, briefly
* enables timer, takes two samples separated by a fixed 256-iteration loop,
* restores FF42 and FF7F and then CC before any OS call. No F$Sleep or output
* while enabled. FF41/43/44 read side effects and timer phase are unknown.
* Does not write FF40/43/44/45 or touch vectors. A CPU reset or external
* interruption before restoration cannot be recovered in software.
* D/X/CC are scratch; U is process-local storage; I$WritLn errors exit.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Saved   rmb 1
Mask    rmb 1
Feature rmb 1
Samples rmb 9
Buf     rmb 41
MemSize equ .
Name    fcs 'mmenable'
        fcb 1
Template fcc 'OFF=00/0000 ON1=00/0000 ON2=00/0000'
        fcb 13
Tlen    equ *-Template
Refused fcc 'ABORT: MASK OR TIMER/IRQ ENABLED'
        fcb 13
Rlen    equ *-Refused
Start   pshs cc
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
        leax Samples,u
        bsr Take
        lda Feature,u
        ora #$40
        sta >$ff42
        bsr Take
        ldb #0
Delay   decb
        bne Delay
        bsr Take
        lda Feature,u
        sta >$ff42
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
        leax Samples,u
        leay Buf+4,u
        bsr PutSample
        leay Buf+16,u
        bsr PutSample
        leay Buf+28,u
        bsr PutSample
        lda #1
        leax Buf,u
        ldy #Tlen
        os9 I$WritLn
        bcs Failed
Done    clrb
        os9 F$Exit
Unsafe  lda Saved,u
        sta >$ff7f
        puls cc
        lda #1
        leax Refused,pcr
        ldy #Rlen
        os9 I$WritLn
        bcs Failed
        bra Done
Failed  os9 F$Exit
* Called only while slot 16 is selected. X points at three free bytes.
* Reads status, MSB, LSB in order; X advances three. A/CC clobbered.
Take    lda >$ff41
        sta ,x+
        lda >$ff43
        sta ,x+
        lda >$ff44
        sta ,x+
        rts
* X points at three sample bytes, Y at output's first hex pair.
* X advances three, Y advances seven; A/B/CC clobbered.
PutSample
        lda ,x+
        bsr HexByte
        leay 1,y
        lda ,x+
        bsr HexByte
        lda ,x+
        bsr HexByte
        rts
* A byte in, Y output pointer; A/CC clobbered, Y advances two.
HexByte pshs a
        lsra
        lsra
        lsra
        lsra
        bsr Nibble
        sta ,y+
        puls a
        anda #$0f
        bsr Nibble
        sta ,y+
        rts
Nibble  cmpa #10
        blo Digit
        adda #7
Digit   adda #'0
        rts
        emod
End     equ *

* Phase 13 physical-board baseline. User process; no timer programming.
* Reads the documented read/write IRQ mask ($FF40) and extended feature
* register ($FF42) at virtual slot 16, plus the incoming MPI selector.
* It does not read IRQ status, timer registers, reset registers or sound
* ports. It does not write the mask/feature/timer, start the timer, change
* vectors, issue OS calls while masked, or claim timer ownership.
* A short saved-CC IRQ/FIRQ mask protects the shared MPI select; the full
* prior selector, including CTS bits, is restored on the only path before
* CC is restored. X/D scratch; U is process-local storage. Actual physical
* behavior of the board is not asserted by this diagnostic.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Saved   rmb 1
Mask    rmb 1
Feature rmb 1
Buf     rmb 25
MemSize equ .
Name    fcs 'mmread'
        fcb 1
Template fcc 'FF7F=00 FF40=00 FF42=00'
        fcb 13
Start   leax Template,pcr
        leay Buf,u
        ldb #24
Copy    lda ,x+
        sta ,y+
        decb
        bne Copy
        pshs cc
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
        lda Saved,u
        sta >$ff7f
        puls cc
        leax Buf+5,u
        lda Saved,u
        bsr HexByte
        leax Buf+13,u
        lda Mask,u
        bsr HexByte
        leax Buf+21,u
        lda Feature,u
        bsr HexByte
        lda #1
        leax Buf,u
        ldy #24
        os9 I$WritLn
        bcs Failed
        clrb
        os9 F$Exit
Failed  os9 F$Exit
* A=value; X points to two output bytes. Clobbers A/CC, X advances twice.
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

* Experimental timer load-and-sample diagnostic, OS-9 user state, 6309.
* Exclusive fresh boot only. Guard FF40=0 and FF42 bits 6/7=0 per trial.
* Three independent trials write FF43 then FF44: $0100, $1000, $FFFF. That
* order is an experimental assumption, not a documented hardware contract.
* FF45 is never accessed; enhanced IRQ forwarding and the mask remain off.
* Each trial saves/restores CC, the full FF7F selector and FF42 feature byte.
* Saves status/MSB/LSB before load, after load, immediately after enabling,
* and after 32 bounded status polls, OR-ing all polled bits. Then disables
* timer and restores state
* before any OS calls. The previous count and pending state cannot be
* restored: power-cycle after testing. Status/timer reads may have side effects.
* IRQ/FIRQ are masked for each bounded transaction; no OS calls while masked.
* A reset/power failure may interrupt cleanup. U process-local; X/Y/D/CC
* scratch. I$WritLn failure exits after hardware cleanup. No runtime allocation.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Saved   rmb 1
Mask    rmb 1
Feature rmb 1
Trial   rmb 1
Value   rmb 2
Samples rmb 12
PollSeen rmb 1
Buf     rmb 70
MemSize equ .
Name    fcs 'mmload'
        fcb 1
Values  fdb $0100,$1000,$ffff
Template fcc 'SET=0000 PRE=00/0000 LOAD=00/0000 ON1=00/0000 ON2=00/0000 HIT=00'
        fcb 13
Tlen    equ *-Template
Refused fcc 'ABORT: MASK OR TIMER/IRQ ENABLED'
        fcb 13
Rlen    equ *-Refused
Start   clr Trial,u
Next    leax Values,pcr
        ldb Trial,u
        lslb
        abx
        ldd ,x
        std Value,u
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
        tst Mask,u
        lbne Unsafe
        bita #$c0
        lbne Unsafe
        leax Samples,u
        lbsr Take
        clr PollSeen,u
        lda Value,u
        sta >$ff43
        lda Value+1,u
        sta >$ff44
        lbsr Take
        lda Feature,u
        ora #$40
        sta >$ff42
        lbsr Take
        ldb #32
Poll    lda >$ff41
        ora PollSeen,u
        sta PollSeen,u
        decb
        bne Poll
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
        leay Buf+4,u
        lda Value,u
        bsr HexByte
        lda Value+1,u
        bsr HexByte
        leax Samples,u
        leay Buf+13,u
        bsr PutSample
        leay Buf+26,u
        bsr PutSample
        leay Buf+38,u
        bsr PutSample
        leay Buf+50,u
        bsr PutSample
        leay Buf+62,u
        lda PollSeen,u
        bsr HexByte
        lda #1
        leax Buf,u
        ldy #Tlen
        os9 I$WritLn
        bcs Failed
        inc Trial,u
        lda Trial,u
        cmpa #3
        lblo Next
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
* X sample destination; reads status, MSB, LSB and advances X by three.
* A/CC clobbered. Must be called with slot 16 selected.
Take    lda >$ff41
        sta ,x+
        lda >$ff43
        sta ,x+
        lda >$ff44
        sta ,x+
        rts
* X three sample bytes, Y first output digit; advances X three, Y seven.
* A/CC clobbered.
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

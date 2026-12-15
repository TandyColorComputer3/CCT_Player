* Synthetic Phase 7 queue integration test; no music or audio hardware.
* Ten fixed 64-byte blocks hold two same-sample events each. User process U
* owns all data; X/Y/D/CC scratch. The tests cover invalid user range, bank,
* sequence and timestamp, full/partial acceptance, wrap, IRQ consumption between
* submissions, explicit cancellation and close/reopen. F$Sleep gives other
* processes execution; a bounded retry limit prevents an infinite wait.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Path    rmb 1
Counter rmb 1
Remain  rmb 1
Tries   rmb 1
Cursor  rmb 2
Blocks  rmb 10*64
MemSize equ .
Name    fcs 'rolltest'
        fcb 1
Device  fcc '/roll'
        fcb 13
Start   leax Blocks,u
        clr Counter,u
Build   ldd #$4537
        std ,x
        clra
        ldb Counter,u
        std 2,x
        clra
        clrb
        std 4,x
        std 6,x
        std 8,x
        ldb Counter,u
        std 10,x
        lda #2
        sta 12,x
        clr 13,x
        lda #$20
        sta 14,x
        lda Counter,u
        sta 15,x
        lda #1
        sta 16,x
        lda #$80
        sta 17,x
        lda Counter,u
        sta 18,x
        leax 64,x
        inc Counter,u
        lda Counter,u
        cmpa #10
        blo Build
        leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        lbcs Failed
        sta Path,u
        * Invalid wrapped address and invalid batch length: zero accepted.
        ldx #$fff0
        ldy #1
        lbsr ExpectInvalid
        lbcs FailClose
        leax Blocks,u
        ldy #0
        lbsr ExpectInvalid
        lbcs FailClose
        leax Blocks,u
        ldy #5
        lbsr ExpectInvalid
        lbcs FailClose
        * Invalid bank and sequence must not advance queue/sequence.
        lda #2
        sta Blocks+13,u
        leax Blocks,u
        ldy #1
        lbsr ExpectInvalid
        lbcs FailClose
        clr Blocks+13,u
        lda #1
        sta Blocks+3,u
        leax Blocks,u
        ldy #1
        lbsr ExpectInvalid
        lbcs FailClose
        clr Blocks+3,u
        * Consumer is initially paused: 3 slots, then accept one of 3.
        leax Blocks,u
        ldy #3
        lbsr Submit
        lbcs FailClose
        cmpx #3
        lbne FailClose
        cmpy #0
        lbne FailClose
        * Sequence 3 with timestamp 0 regresses after sequence 2.
        clr Blocks+192+11,u
        leax Blocks+192,u
        ldy #1
        lbsr ExpectInvalid
        lbcs FailClose
        lda #3
        sta Blocks+192+11,u
        leax Blocks+192,u
        ldy #3
        lbsr Submit
        lbcs FailClose
        cmpx #1
        lbne FailClose
        cmpy #1
        lbne FailClose
        lda Path,u
        ldb #$81
        os9 I$SetStt
        lbcs FailClose
        leax Blocks+256,u
        stx Cursor,u
        lda #4
        sta Remain,u
        lda #100
        sta Tries,u
Retry   ldx Cursor,u
        clra
        ldb Remain,u
        tfr d,y
        lbsr Submit
        lbcs FailClose
        cmpy #1
        lbhi FailClose
        tfr x,d
        subb Remain,u       * accepted must be <= remaining
        lbhi FailClose
        tfr x,d
        pshs b
        lslb
        rola
        lslb
        rola
        lslb
        rola
        lslb
        rola
        lslb
        rola
        lslb
        rola
        addd Cursor,u
        std Cursor,u
        puls b
        lda Remain,u
        pshs b
        suba ,s+
        sta Remain,u
        beq WaitEight
        dec Tries,u
        lbeq FailClose
        ldx #2
        os9 F$Sleep
        lbcs FailClose
        bra Retry
WaitEight
        ldy #8
        lbsr WaitConsumed
        lbcs FailClose
        * Cancel a queued, unconsumed block and then verify resumed sequence.
        lda Path,u
        ldb #$82
        os9 I$SetStt
        lbcs FailClose
        leax Blocks+512,u
        ldy #1
        lbsr Submit
        lbcs FailClose
        cmpx #1
        lbne FailClose
        lda Path,u
        ldb #$82
        os9 I$SetStt
        lbcs FailClose
        lda Path,u
        ldb #$81
        os9 I$SetStt
        lbcs FailClose
        leax Blocks+576,u
        ldy #1
        lbsr Submit
        lbcs FailClose
        cmpx #1
        lbne FailClose
        ldy #9
        lbsr WaitConsumed
        lbcs FailClose
        lda Path,u
        ldb #$81
        os9 I$GetStt
        lbcs FailClose
        cmpx #0
        lbne FailClose
        cmpy #10
        lbne FailClose
        lda Path,u
        os9 I$Close
        lbcs Failed
        * New owner/open begins with an empty queue and reset counters.
        leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        lbcs Failed
        sta Path,u
        lda Path,u
        ldb #$80
        os9 I$GetStt
        lbcs FailClose
        cmpx #0
        lbne FailClose
        cmpy #0
        lbne FailClose
        lda Path,u
        os9 I$Close
        lbcs Failed
Passed  clrb
        os9 F$Exit
Submit  lda Path,u
        ldb #$80
SubmitCall
        os9 I$SetStt
SubmitReturn
        rts
ExpectInvalid
        lbsr Submit
        bcs InvalidBad
        cmpx #0
        bne InvalidBad
        cmpy #2
        bne InvalidBad
        andcc #$fe
        rts
InvalidBad
        orcc #1
        rts
* Y=desired total consumed. At most 100 two-tick polls, error on timeout.
WaitConsumed
        pshs y
        lda #100
        sta Tries,u
WaitLoop
        lda Path,u
        ldb #$80
        os9 I$GetStt
        bcs WaitFail
        cmpy ,s
        beq WaitOK
        dec Tries,u
        beq WaitFail
        ldx #2
        os9 F$Sleep
        bcs WaitFail
        bra WaitLoop
WaitOK  leas 2,s
        andcc #$fe
        rts
WaitFail
        leas 2,s
        orcc #1
        rts
FailClose
        lda Path,u
        os9 I$Close
Failed  ldb #1
        os9 F$Exit
        emod
End     equ *

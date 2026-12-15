* Isolated experiment: load a bounded, predecoded OPL event prefix before start.
* Ordinary user process. U=private data; D/X/Y/CC scratch. No direct hardware
* access or MMU manipulation. Input file layout: BE count word then five-byte
* records: BE tick, bank 0/1/FF terminal, register, value. Generated locally;
* music and its predecoded form must not be committed.
* I$Open/I$Read/I$Close load the whole bounded file before opening /opls.
* I$SetStt sends scalar events; F$Sleep yields on ring full. Failure exits via
* F$Exit after closing owned paths; no printing, disk I/O or decoding occurs
* during playback. IRQ work remains entirely in the unmodified driver.
H6309 equ 1
        include os9.d
        ifndef DIAG_YIELD
DIAG_YIELD equ 128
        endc
        ifndef DIAG_RETRY
DIAG_RETRY equ 2
        endc
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
SongPath rmb 1
ChipPath rmb 1
Started rmb 1
Burst rmb 1
SaveErr rmb 1
Cursor rmb 2
Remain rmb 2
BytesRead rmb 2
Buffer rmb 11000
MemSize equ .
Name    fcs 'oplpre'
        fcb 1
Song    fcc '/d1/predecode.dat'
        fcb 13
Device  fcc '/opls'
        fcb 13
Start   lda #$ff
        sta SongPath,u
        sta ChipPath,u
        clr Started,u
        clr Burst,u
        clr SaveErr,u
        ifdef DIAG_PRIORITY
        * Explicit experimental priority; F$ID gets this process, F$SPrior
        * changes only it. No global state is patched; both calls can fail.
        os9 F$ID
        lbcs Exit
        ldb #DIAG_PRIORITY
        os9 F$SPrior
        lbcs Exit
        endc
        leax Song,pcr
        lda #READ.
        os9 I$Open
        lbcs Exit
        sta SongPath,u
        leax Buffer,u
        ldy #11000
        pshs u
        os9 I$Read
        pshs cc
        puls cc,u
        lbcs Fail
        sty BytesRead,u
        lda SongPath,u
        os9 I$Close
        lbcs Fail
        lda #$ff
        sta SongPath,u
        ldy BytesRead,u
        cmpy #7
        lblo Invalid
        leax Buffer,u
        ldd ,x++
        std Remain,u
        lbeq Invalid
        stx Cursor,u
        * Validate exact byte length: count <=2199 and 5*count+2 == Y.
        ldx #2199
        cmpd #2199
        lbhi Invalid
        pshs d
        lslb
        rola
        lslb
        rola
        addd ,s++
        addd #2
        pshs y
        cmpd ,s++
        lbne Invalid
        leax Device,pcr
        lda #UPDAT.+SHARE.
        os9 I$Open
        lbcs Fail
        sta ChipPath,u
        ldx #1                 * select OPL3 before recording queued notes
        lda ChipPath,u
        ldb #$83
        os9 I$SetStt
        lbcs Fail
Next    ldx Cursor,u
        ifdef DIAG_PAIR
        * User context: batch only two adjacent, same-deadline ordinary writes.
        * The private record buffer was length-checked before playback. R$U
        * carries a value, never an address; restore this process's U on all
        * returns. A partial pair advances only the accepted first record.
        ldd Remain,u
        cmpd #2
        blo ScalarNext
        lda 2,x
        cmpa #1
        bhi ScalarNext
        lda 7,x
        cmpa #1
        bhi ScalarNext
        ldd ,x
        cmpd 5,x
        bne ScalarNext
        ldb 2,x
        lslb
        orb 7,x
        addb #$90
        ldy 3,x
        lda ChipPath,u
        pshs u
        ldx Cursor,u
        ldu 8,x
        ldx ,x
        os9 I$SetStt
        puls u
        bcs PairSendFailed
        cmpx #2
        ifdef DIAG_DEADLINE
        lbne Accepted
        else
        bne Accepted
        endc
        ldd Cursor,u
        addd #5
        std Cursor,u
        ldd Remain,u
        subd #1
        std Remain,u
        lbra Accepted
PairSendFailed
        cmpb #E$DevBsy
        lbne Fail
        lbra PairFull
ScalarNext
        endc
        ldb 2,x
        cmpb #$ff
        beq EndCode
        cmpb #0
        beq Bank0
        cmpb #1
        lbne Invalid
        ldb #$88
        bra Send
Bank0   ldb #$80
        bra Send
EndCode ldb #$8a
Send    lda ChipPath,u
        ldx Cursor,u
        ldy 3,x
        ldx ,x
        os9 I$SetStt
        bcc Accepted
        cmpb #E$DevBsy
        lbne Fail
        ifdef DIAG_PAIR
PairFull
        endc
        tst Started,u
        bne Check
        lda ChipPath,u
        ldb #$81
        os9 I$SetStt
        lbcs Fail
        inc Started,u
Check   lda ChipPath,u
        ldb #$80
        os9 I$GetStt
        lbcs Fail
        cmpx #1
        ifdef DIAG_DEADLINE
        lbne NotReady
        else
        bne NotReady
        endc
        ifdef DIAG_DEADLINE
        * User-state diagnostic: the snapshot is not a promise of wakeup.
        * Retry an already non-full ring; otherwise use the driver's bounded
        * tick/last-deadline snapshot to choose cooperative yield or sleep.
        * No OS call runs with interrupts masked; aborts use the normal path.
        cmpy #240
        lblo Next
        lda ChipPath,u
        ldb #$82
        os9 I$GetStt
        lbcs Fail
        tfr y,d
        pshs x
        subd ,s++
        bmi DiagUrgent
        cmpd #32
        blo DiagUrgent
        ldx #2
        bra DiagSleep
DiagUrgent
        ldx #1
DiagSleep
        else
        ldx #DIAG_RETRY
        endc
        os9 F$Sleep
        lbcs Fail
        lbra Next
Accepted
        ldd Cursor,u
        addd #5
        std Cursor,u
        ldd Remain,u
        subd #1
        std Remain,u
        beq DrainStart
        inc Burst,u
        lda Burst,u
        cmpa #DIAG_YIELD
        lblo Next
        clr Burst,u
        ldx #1
        os9 F$Sleep
        lbcs Fail
        lbra Next
DrainStart
        tst Started,u
        bne Drain
        lda ChipPath,u
        ldb #$81
        os9 I$SetStt
        lbcs Fail
Drain   lda ChipPath,u
        ldb #$80
        os9 I$GetStt
        lbcs Fail
        cmpx #2
        beq Close
        cmpx #1
        bne NotReady
        ldx #5
        os9 F$Sleep
        lbcs Fail
        bra Drain
NotReady ldb #E$NotRdy
        bra Fail
Invalid ldb #E$BMode
Fail    stb SaveErr,u
Close   lda ChipPath,u
        bmi CloseSong
        os9 I$Close
CloseSong
        lda SongPath,u
        bmi Done
        os9 I$Close
Done    ldb SaveErr,u
Exit    os9 F$Exit
        emod
End     equ *

* mstate: test-only OS-9 user-state wrapper around standard EOU diagnostics.
* It runs mfree, pmap, procs -e and mdir -e in sequence.
* stdout/stderr are inherited; redirect from Shell to preserve the report.
* No privileged calls, IRQ changes, system-memory reads, audio or file writes
* are performed directly by this module. The standard tools and this extra
* process consume resources, so snapshots include their observation overhead.
* F$Fork takes X command name, U CR-terminated parameter, Y parameter length,
* D=$1100; A returns PID. F$Wait returns completed PID A and status B.
* X/Y/D/CC are scratch; U remains private data; OS errors are reported.
H6309 equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Index   rmb 1
Child   rmb 1
Status  rmb 1
Buf     rmb 20
MemSize equ .
Name    fcs 'mstate'
        fcb 1
CmdFree fcs '/dd/cmds/mfree'
CmdMap  fcs '/dd/cmds/pmap'
CmdProc fcs '/dd/cmds/procs'
CmdMdir fcs '/dd/cmds/mdir'
Empty   fcb 13
Eend    equ *
OptProc fcc '-e'
        fcb 13
Oend    equ *
Heads   fcc 'MSTATE: MFREE'
        fcb 13
        fcc 'MSTATE: PMAP'
        fcb 13
        fcc 'MSTATE: PROCS'
        fcb 13
        fcc 'MSTATE: MDIR EXTENDED'
        fcb 13
        fcb 0
DoneMsg fcc 'MSTATE: COMPLETE'
        fcb 13
DoneLen equ *-DoneMsg
Start   clr Index,u
Next    leax Heads,pcr
        ldb Index,u
        beq HeadFound
Skip    lda ,x+
        cmpa #13
        bne Skip
        decb
        bne Skip
HeadFound
        pshs x
Scan    lda ,x+
        cmpa #13
        bne Scan
        tfr x,d
        subd ,s++
        tfr d,y
        subr y,x
        lda #1
        os9 I$WritLn
        lbcs Fail
        ldb Index,u
        cmpb #0
        beq GetFree
        cmpb #1
        beq GetMap
        cmpb #2
        beq GetProc
        leax CmdMdir,pcr
        leay OptProc,pcr
        ldd #Oend-OptProc
        bra Fork
GetFree leax CmdFree,pcr
        leay Empty,pcr
        ldd #Eend-Empty
        bra Fork
GetMap  leax CmdMap,pcr
        leay Empty,pcr
        ldd #Eend-Empty
        bra Fork
GetProc leax CmdProc,pcr
        leay OptProc,pcr
        ldd #Oend-OptProc
        bra Fork
Fork    pshs u
        tfr y,u
        tfr d,y
        ldd #$1100
        os9 F$Fork
        pshs cc
        puls cc,u
        bcs ForkErr
        sta Child,u
        os9 F$Wait
        bcs ForkErr
        cmpa Child,u
        bne BadChild
        stb Status,u
        bsr PrintStatus
        bcs Fail
        inc Index,u
        lda Index,u
        cmpa #4
        lblo Next
        lda #1
        leax DoneMsg,pcr
        ldy #DoneLen
        os9 I$WritLn
        bcs Fail
        clrb
Fail    os9 F$Exit
ForkErr stb Status,u
        bsr PrintStatus
        ldb Status,u
        os9 F$Exit
BadChild ldb #1
        os9 F$Exit
* Print child status in hex; zero means success; A/B/X/Y/CC clobbered.
PrintStatus
        leax StatusTemplate,pcr
        leay Buf,u
        ldb #StatusLen
Pcopy   lda ,x+
        sta ,y+
        decb
        bne Pcopy
        lda Status,u
        pshs a
        lsra
        lsra
        lsra
        lsra
        bsr Nibble
        sta Buf+14,u
        puls a
        anda #$0f
        bsr Nibble
        sta Buf+15,u
        lda #1
        leax Buf,u
        ldy #StatusLen
        os9 I$WritLn
        rts
Nibble  cmpa #10
        blo Digit
        adda #7
Digit   adda #'0
        rts
StatusTemplate fcc 'MSTATE STATUS=00'
        fcb 13
StatusLen equ *-StatusTemplate
        emod
End     equ *

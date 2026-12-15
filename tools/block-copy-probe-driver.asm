* Phase 6 transport experiment, NOT an audio driver. One owner, one 64-byte
* private system scratch area, no consumer and no IRQ registration. SetStat
* $80 copies X=user logical source, Y=byte length (1..64) through F$Move.
* X returns accepted bytes, Y returns modulo-256 byte sum. Invalid length,
* wrap, I/O-page access, missing user task or invalid DAT entries fail before
* the copy. Scratch is never published: this tests transport cost only, not
* a block queue, format validation, cancellation, or playback correctness.
* F$Move is issued from driver system context and may temporarily mask IRQs;
* the <=64-byte cap bounds this one experiment. U=driver static. X/Y/D/CC
* scratch. The OS-9 call may fail; saved U is restored on all return paths.
H6309 equ 1
        include os9.d
        include scf.d
        mod End,Name,Drivr+Objct,ReEnt,Entry,MemSize
        fcb UPDAT.+SHARE.
Name    fcs 'BlockCopyProbe'
        fcb 1
        org V.SCF
Owner   rmb 2
Frame   rmb 2
Source  rmb 2
Length  rmb 2
LastAddr rmb 2
Scratch rmb 64
MemSize equ .
Entry   lbra Init
        lbra Read
        lbra Unknown
        lbra GetStat
        lbra SetStat
        lbra Term
Init    clra
        clrb
        std Owner,u
        rts
Term    clrb
        rts
Read    comb
        ldb #E$EOF
        rts
Unknown comb
        ldb #E$UnkSvc
        rts
Busy    comb
        ldb #E$DevBsy
        rts
Invalid comb
        ldb #E$BMode
        rts
* Diagnostic readback of the private scratch only. X=0..63, Y=byte. No
* consumer can access scratch, and the single owner has serialized calls.
GetStat cmpa #$81
        lbne Unknown
        cmpy Owner,u
        lbne Busy
        ldy PD.RGS,y
        ldd R$X,y
        cmpd #64
        lbhs Invalid
        leax Scratch,u
        lda d,x
        tfr a,b
        clra
        std R$Y,y
        clrb
        rts
SetStat cmpa #SS.Open
        lbeq Open
        cmpy Owner,u
        bne Busy
        cmpa #SS.Close
        lbeq Close
        cmpa #$80
        bne Unknown
        ldy PD.RGS,y
        sty Frame,u
        ldd R$Y,y
        beq Invalid
        cmpd #64
        bhi Invalid
        std Length,u
        ldx R$X,y
        stx Source,u
        tfr x,d
        addd Length,u
        bcs Invalid
        subd #1
        cmpd #$fe00          * never address the fixed top/I/O page
        lbhs Invalid
        std LastAddr,u
        ldx <D.Proc
        lda P$Task,x
        beq Invalid          * require a live user task
        leax P$DATImg,x
        lda Source,u
        lsra
        lsra
        lsra
        lsra
        anda #$0e            * two-byte DAT entry for first 8 KiB slot
        ldd a,x
        cmpd #256
        lbhs Invalid
        lda LastAddr,u
        lsra
        lsra
        lsra
        lsra
        anda #$0e            * validate last slot as well (length <=64)
        ldd a,x
        cmpd #256
        lbhs Invalid
        ldx <D.Proc
        lda P$Task,x         * EOU task-based source and system destination
        ldb <D.SysTsk
        ldx Source,u
        ldy Length,u
        pshs u
        leau Scratch,u
MoveCall
        os9 F$Move           * system-state call; no pointer retained
MoveReturn
        puls u
        bcs Return
        leax Scratch,u
        ldy Length,u
        clrb
SumNext addb ,x+
        leay -1,y
        bne SumNext
        clra
        ldy Frame,u
        std R$Y,y
        ldx Length,u
        stx R$X,y
        clrb
Return  rts
Open    ldd Owner,u
        lbne Busy
        sty Owner,u
        clrb
        rts
Close   clra
        clrb
        std Owner,u
        rts
        emod
End     equ *

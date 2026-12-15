* Phase 8 isolated, non-player OPL bus/IRQ benchmark. System driver context.
* Owns one path; F$IRQ/F$VIRQ registrations belong to device Init/Term.
* Each enabled callback writes 12 alternating banks, register $20,
* value 0. No notes, parsing, allocation or OS calls in IRQ. Not a player.
* WriteOPL saves incoming CC, D and MPI selection; masks only each transaction,
* selects virtual slot 5 and restores the incoming MPI and CC. Two LBRN gaps
* after address and data conservatively exceed 32 OPL clocks at assumed
* 14.31818 MHz; actual board clock and bus margins require physical testing.
* GetStat $80 returns X=number of callback services. SetStat $81 enables,
* $82 disables. U=driver static, IRQ clobbers D/X and returns B=0.
H6309 equ 1
        include os9.d
        include scf.d
        mod End,Name,Drivr+Objct,ReEnt,Entry,MemSize
        fcb UPDAT.+SHARE.
Name    fcs 'OPLBench'
        fcb 1
        org V.SCF
Packet  rmb 5
Owner   rmb 2
Enabled rmb 1
Services rmb 2
IRQInstalled rmb 1
TimerInstalled rmb 1
MemSize equ .
Entry   lbra Init
        lbra Read
        lbra Unknown
        lbra GetStat
        lbra SetStat
        lbra Term
Poll    fcb 0,1,10
Init    clr IRQInstalled,u
        clr TimerInstalled,u
        lda #$80
        sta Packet+Vi.Stat,u
        ldd #1
        std Packet+Vi.Rst,u
        leax Packet+Vi.Stat,u
        tfr x,d
        leax Poll,pcr
        leay IRQ,pcr
        os9 F$IRQ
        bcs Ret
        inc IRQInstalled,u
        ldd #1
        ldx #1
        leay Packet,u
        os9 F$VIRQ
        bcc Ready
        pshs cc,b
        bsr RemoveIRQ
        puls cc,b,pc
Ready   inc TimerInstalled,u
OK      clrb
Ret     rts
Term    tst TimerInstalled,u
        beq RemoveIRQ
        ldx #0
        leay Packet,u
        os9 F$VIRQ
        bcs Ret
        clr TimerInstalled,u
RemoveIRQ
        tst IRQInstalled,u
        beq OK
        leax Packet+Vi.Stat,u
        tfr x,d
        ldx #0
        os9 F$IRQ
        bcs Ret
        clr IRQInstalled,u
        clrb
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
SetStat cmpa #SS.Open
        beq Open
        cmpy Owner,u
        bne Busy
        cmpa #SS.Close
        beq Close
        cmpa #$81
        beq Enable
        cmpa #$82
        beq Disable
        bra Unknown
Open    ldd Owner,u
        bne Busy
        sty Owner,u
        clr Enabled,u
        clr Services,u
        clr Services+1,u
        clrb
        rts
Close   clr Enabled,u
        clra
        clrb
        std Owner,u
        rts
Enable  lda #1
        sta Enabled,u
        clrb
        rts
Disable clr Enabled,u
        clrb
        rts
GetStat cmpy Owner,u
        bne Busy
        cmpa #$80
        bne Unknown
        ldy PD.RGS,y
        pshs cc
        orcc #$50
        ldd Services,u
        std R$X,y
        puls cc
        clrb
        rts
* Bounded loop = 12 synthetic writes. The IRQ wrapper supplies state save.
IRQ     lda #$80
        sta Packet+Vi.Stat,u
        tst Enabled,u
        beq IRQDone
        ldx #0
Loop    tfr x,d
        bitb #1
        beq BankZero
        ldd #$2000
        lbsr BankOne
        bra Next
BankZero
        ldd #$2000
        lbsr Bank0
Next    leax 1,x
        cmpx #12
        blo Loop
        ldd Services,u
        addd #1
        std Services,u
IRQDone clrb
        rts
* D=register/value, U static; both restore MPI/CC. Gaps explicitly measured
* by host taps at the bus; no assumption of physical board validation.
Bank0   pshs cc,d
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$f0
        ora #4
        sta >$ff7f
        lda 2,s
        sta >$ff50
        lbrn Bank0
        lbrn Bank0
        ldb 3,s
        stb >$ff51
        bra Gap
BankOne pshs cc,d
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$f0
        ora #4
        sta >$ff7f
        lda 2,s
        sta >$ff52
        lbrn BankOne
        lbrn BankOne
        ldb 3,s
        stb >$ff53
Gap     lbrn Gap
        lbrn Gap
        puls a
        sta >$ff7f
        puls cc,d,pc
        emod
End     equ *

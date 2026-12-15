* Isolated Phase 7 SCF queue experiment; no audio hardware access.
* Four 64-byte slots, one owner/producer, simulated IRQ consumer of at most
* one block per 60 Hz callback. Each source slot is copied by F$Move directly
* into a free, unpublished system slot; only after validation does a saved-CC
* critical section advance Tail and Count. IRQ reads slots only when Count>0.
* A slot holds 'E7', BE sequence word, BE absolute 64-bit sample, count 1..17,
* then count triples (bank 0/1, full register, value); unused bytes ignored.
* All events in a slot share the exact sample. Timestamps must not decrease.
* SetStat $80: X=user pointer, Y=number of fixed 64-byte blocks (1..4).
* Returns X=accepted prefix, Y=0 complete/1 full/2 invalid/3 copy failure;
* partial results never publish the invalid or unfilled slot. One owner path,
* not forked. $81 enables IRQ consumption; $82 pauses and cancels queued
* blocks, advancing the consumer sequence to the next producer sequence.
* GetStat $80 returns X=occupancy, Y=consumed; $81 X=errors, Y=next sequence.
* IRQ does not parse VGM, call OS services, allocate, block or touch hardware.
* IRQ verifies sequence and removes at most one published slot per callback.
* F$Move runs only in system process context; it may briefly mask interrupts.
* No direct MMU writes. U=driver static, X/Y/D/CC scratch; all saved masks
* restored on every publication, cancellation and close path.
H6309 equ 1
        include os9.d
        include scf.d
        mod End,Name,Drivr+Objct,ReEnt,Entry,MemSize
        fcb UPDAT.+SHARE.
Name    fcs 'RollProbe'
        fcb 1
        org V.SCF
Packet  rmb 5
Owner   rmb 2
Frame   rmb 2
Source  rmb 2
EndAddr rmb 2
NextSeq rmb 2
ReadSeq rmb 2
Consumed rmb 2
Errors  rmb 2
LastTime rmb 8
HaveTime rmb 1
Wanted  rmb 1
Accepted rmb 1
Count   rmb 1
Head    rmb 1
Tail    rmb 1
Enabled rmb 1
IRQInstalled rmb 1
TimerInstalled rmb 1
Slots   rmb 4*64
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
        bcs Return
        inc IRQInstalled,u
        ldd #1
        ldx #1
        leay Packet,u
        os9 F$VIRQ
        bcc TimerReady
        pshs cc,b
        bsr RemoveIRQ
        puls cc,b,pc
TimerReady
        inc TimerInstalled,u
        clrb
Return  rts
Term    tst TimerInstalled,u
        beq RemoveIRQ
        ldx #0
        leay Packet,u
        os9 F$VIRQ
        bcs Return
        clr TimerInstalled,u
RemoveIRQ
        tst IRQInstalled,u
        beq OK
        leax Packet+Vi.Stat,u
        tfr x,d
        ldx #0
        os9 F$IRQ
        bcs Return
        clr IRQInstalled,u
OK      clrb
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
        lbeq Open
        cmpy Owner,u
        lbne Busy
        cmpa #SS.Close
        lbeq Close
        cmpa #$81
        lbeq Enable
        cmpa #$82
        lbeq Cancel
        cmpa #$80
        lbne Unknown
        ldy PD.RGS,y
        sty Frame,u
        clr Accepted,u
        ldd R$Y,y
        lbeq InvalidResult
        cmpd #4
        lbhi InvalidResult
        stb Wanted,u
        ldx R$X,y
        stx Source,u
        * At most 256 bytes; validate no wrap or top/I/O space, plus both
        * endpoint DAT entries before F$Move. One process owns this path.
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
        pshs d
        tfr x,d
        addd ,s++
        lbcs InvalidResult
        subd #1
        cmpd #$fe00
        lbhs InvalidResult
        std EndAddr,u
        ldx <D.Proc
        lda P$Task,x
        lbeq InvalidResult
        leax P$DATImg,x
        lda Source,u
        lsra
        lsra
        lsra
        lsra
        anda #$0e
        ldd a,x
        cmpd #256
        lbhs InvalidResult
        lda EndAddr,u
        lsra
        lsra
        lsra
        lsra
        anda #$0e
        ldd a,x
        cmpd #256
        bhs InvalidResult
BatchNext
        lda Count,u
        cmpa #4
        bhs FullResult
        * Tail is not visible to the consumer while Count excludes it.
        lbsr TailAddress
        pshs x
        ldx <D.Proc
        lda P$Task,x
        ldb <D.SysTsk
        ldx Source,u
        ldy #64
        pshs u
        ldu 2,s              * destination slot saved just beneath U
CopyCall
        os9 F$Move
CopyReturn
        puls u
        puls x
        bcs CopyFailed
        bsr Validate
        bcs InvalidResult
        * Single producer owns NextSeq/LastTime. IRQ touches neither.
        ldd 4,x
        std LastTime,u
        ldd 6,x
        std LastTime+2,u
        ldd 8,x
        std LastTime+4,u
        ldd 10,x
        std LastTime+6,u
        lda #1
        sta HaveTime,u
        ldd NextSeq,u
        addd #1
        std NextSeq,u
PublishBegin
        pshs cc
        orcc #$50
        inc Tail,u
        lda Tail,u
        anda #3
        sta Tail,u
        inc Count,u
PublishEnd
        puls cc
        ldd Source,u
        addd #64
        std Source,u
        inc Accepted,u
        lda Accepted,u
        cmpa Wanted,u
        blo BatchNext
        clrb
        bra Result
FullResult ldb #1
        bra Result
InvalidResult ldb #2
        bra Result
CopyFailed ldb #3
Result  ldy Frame,u
        clra
        std R$Y,y
        ldb Accepted,u
        std R$X,y
        lbra OK
* X returns the unpublished Tail slot. B is an unsigned offset; U retained.
TailAddress
        ldb Tail,u
        lslb
        lslb
        lslb
        lslb
        lslb
        lslb
        leax Slots,u
        abx
        rts
* Validate complete copied slot. X=slot, U=static; Y/D/CC scratch.
* No IRQ masking. Returns carry set on invalid; no metadata is published.
Validate
        ldd ,x
        cmpd #$4537          * ASCII 'E7'
        bne BadBlock
        ldd 2,x
        cmpd NextSeq,u
        bne BadBlock
        ldb 12,x
        beq BadBlock
        cmpb #17
        bhi BadBlock
        leay 13,x
CheckBanks
        lda ,y
        cmpa #1
        bhi BadBlock
        leay 3,y
        decb
        bne CheckBanks
        tst HaveTime,u
        beq ValidBlock
        pshs x
        leax 4,x
        leay LastTime,u
        ldb #8
CheckTime
        lda ,x+
        cmpa ,y+
        blo BadTime
        bhi GoodTime
        decb
        bne CheckTime
GoodTime
        puls x
ValidBlock
        andcc #$fe
        rts
BadTime puls x
BadBlock
        orcc #1
        rts
Open    ldd Owner,u
        lbne Busy
        pshs cc
        orcc #$50
        sty Owner,u
        clra
        clrb
        std NextSeq,u
        std ReadSeq,u
        std Consumed,u
        std Errors,u
        sta Count,u
        sta Head,u
        sta Tail,u
        sta Enabled,u
        sta HaveTime,u
        puls cc
        lbra OK
Close   bsr Cancel
        clra
        clrb
        std Owner,u
        rts
Enable  pshs cc
        orcc #$50
        lda #1
        sta Enabled,u
        puls cc
        lbra OK
Cancel  pshs cc
        orcc #$50
        clr Enabled,u
        clr Count,u
        clr Head,u
        clr Tail,u
        ldd NextSeq,u
        std ReadSeq,u
        puls cc
        clrb
        rts
GetStat cmpy Owner,u
        lbne Busy
        cmpa #$80
        beq Status
        cmpa #$81
        lbne Unknown
        ldy PD.RGS,y
        pshs cc
        orcc #$50
        ldd Errors,u
        std R$X,y
        ldd NextSeq,u
        bra StatusY
Status  ldy PD.RGS,y
        pshs cc
        orcc #$50
        clra
        ldb Count,u
        std R$X,y
        ldd Consumed,u
StatusY std R$Y,y
        puls cc
        lbra OK
* IRQ system context: acknowledge packet; no OS calls or loops. One slot at
* most. Sequence error increments Errors but still dequeues to remain bounded.
IRQ     lda #$80
        sta Packet+Vi.Stat,u
        tst Enabled,u
        beq IRQDone
        tst Count,u
        beq IRQDone
        ldb Head,u
        lslb
        lslb
        lslb
        lslb
        lslb
        lslb
        leax Slots,u
        abx
ConsumeBlock
        ldd 2,x
        cmpd ReadSeq,u
        beq SequenceOK
        ldd Errors,u
        addd #1
        std Errors,u
SequenceOK
        ldd ReadSeq,u
        addd #1
        std ReadSeq,u
        ldd Consumed,u
        addd #1
        std Consumed,u
        inc Head,u
        lda Head,u
        anda #3
        sta Head,u
        dec Count,u
IRQDone clrb
        rts
        emod
End     equ *

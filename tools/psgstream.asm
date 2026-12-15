; Experimental streaming CoCoPSG/GMC driver. HD6309 EOU SCF system context.
; Queue storage belongs to IOMan or, with OPL_BLOCK_RING, driver-owned
; physical RAM. Neither depends on the producer's logical map.
; One owner path; one producer. Atomic Append may refill while Running.
; SetStat $80: append X=modulo tick, Y=register:value. CoCoPSG uses
; registers 0..13; GMC uses register 0 and one raw command byte in value.
; FE=no-op and FF=end in either build.
; $81 starts preloaded stream; $82 stops/mutes. GetStat $80: X=state,
; Y=remaining records; $81: X=over-budget ticks,Y=underruns.
; Resource SetStat $84/$85/$86/$87: allocate/map/clear/free one owned block.
; Only the opening process may use this path; cctirq never forks with it open.
; States 0=loading,1=running,2=complete,3=underrun,4=stopped.
; IRQ consumes <=16 records/tick, including no-op markers. The opt-in
; OPL_DENSE cached loop tests 26 within the former measured IRQ time.
; Overflow stays queued for the next tick. In the OPL_ASSIST test the
; owning SCF path can help with deferred writes between callbacks.
; OPL_PRIME adds SetStat $8B for tick-zero setup before Start.
; OPL_ASSIST adds SetStat $8C for due writes during the final drain.
; OPL_QUIET arms our VIRQ packet for the next committed deadline.
; OPL_WORKER_WAIT shares the count and assists on sealed status reads.
; No OS calls, process pointers, allocation, parser or wait in IRQ context.
; Separate module; the original PSGQueue remains eight writes/tick.
        ifdef OPL_WORKER_WAIT
        ifndef OPL_QUIET
        error Worker wait requires the quiet VIRQ packet
        endc
        ifndef OPL_ASSIST
        error Worker wait requires assisted drain
        endc
        endc
        ifdef OPL_QUIET
        ifndef OPL_PAGED
        error Quiet countdown needs the private paged service
        endc
        ifndef OPL_DENSE
        error Quiet countdown requires the dense IRQ consumer
        endc
        ifdef OPL_DEADLINE_DIAG
        error Quiet countdown preloads Ticks while waiting
        endc
        endc
        ifndef IRQ_BUDGET
IRQ_BUDGET equ 16
        endc
        ifdef OPL_BLOCK_RING
        ifndef OPL_DRIVER
        error OPL_BLOCK_RING requires OPL_DRIVER
        endc
        endc
        ifdef OPL_QUEUE_1024
OPL_QUEUE_512 equ 1     ; select shared word-index implementation
        endc
        ifdef OPL_QUEUE_768
OPL_QUEUE_512 equ 1     ; select shared word-index implementation
        endc
        ifdef OPL_DRIVER
        ifdef OPL_QUEUE_1024
QUEUE_CAP equ 1024      ; opt-in: 16-bit indices, 5 KiB records and tags
        else
        ifdef OPL_QUEUE_768
QUEUE_CAP equ 768       ; opt-in: 16-bit indices, 3.75 KiB records and tags
        else
        ifdef OPL_QUEUE_512
QUEUE_CAP equ 512       ; opt-in: two-byte indices, eleven-page candidate
        else
QUEUE_CAP equ 240       ; six system pages with bank sidecar, all writes retained
        endc
        endc
        endc
        else
QUEUE_CAP equ 256
        endc
H6309 equ 1
        include os9.d
        include scf.d
        ifdef OPL_PAGED
        mod End,Name,Drivr+Objct,ReEnt,Entry,V.SCF
        else
        mod End,Name,Drivr+Objct,ReEnt,Entry,MemSize
        endc
        fcb UPDAT.+SHARE.
        ifdef OPL_DRIVER
        ifdef OPL_OPEN_PROBE
        ifdef OPL_TINY_PROBE
        ifdef OPL_PROBE_6
Name    fcs "OPLPrb6"
        else
        ifdef OPL_PROBE_5
Name    fcs "OPLPrb5"
        else
        ifdef OPL_PROBE_4
Name    fcs "OPLPrb4"
        else
Name    fcs "OPLPrbTiny"
        endc
        endc
        endc
        else
Name    fcs "OPLProbe"
        endc
        else
        ifdef OPL_PAGED
Name    fcs "OPLPages"
        else
Name    fcs "OPLStream"
        endc
        endc
        else
        ifdef GMC_DRIVER
Name    fcs "GMCStream"
        else
Name    fcs "PSGStream"
        endc
        endc
        fcb 1
        org V.SCF
Packet  rmb 5
Owner   rmb 2
Ticks   rmb 2
Count   rmb 2
        ifdef OPL_QUEUE_512
Head    rmb 2           ; big-endian ring index, 0..511
Tail    rmb 2
        else
Head    rmb 1
Tail    rmb 1
        endc
State   rmb 1
Last    rmb 2
Budgets rmb 2
Unders  rmb 2
Sealed  rmb 1
Limit   rmb 1
PreviousControl rmb 1
        ifdef OPL_BLOCK_RING
RingBlock rmb 2         ; F$AllRAM result separate from song ownership
        ifdef OPL_ASSIST
Deferred rmb 1          ; IRQ hit its limit, SCF may check the next deadline
        endc
RingRead rmb 2          ; absolute pointers inside temporary system window
RingWrite rmb 2
        ifdef OPL_TWO_BLOCKS
ReadBank rmb 1          ; IRQ owns the read bank, SCF owns the write bank
WriteBank rmb 1
        endc
        ifdef OPL_READ_CACHE
CacheRecords equ 8
CacheLeft rmb 1         ; published entries still counted in Count
CacheNext rmb 2
ReadEvent rmb 5*CacheRecords
        else
ReadEvent rmb 5         ; tick, register, value, bank or marker
        endc
WriteEvent rmb 5        ; IRQ and SCF need separate scratch
AppendKind rmb 1
ActiveBank rmb 1
Prepared rmb 1
        else
        ifdef OPL_TINY_PROBE
Queue   rmb 1           ; never accessed: $84 deliberately fails first
        else
Queue   rmb QUEUE_CAP*4
        endc
        ifdef OPL_DRIVER
        ifdef OPL_TINY_PROBE
QueueKind rmb 1         ; no append/IRQ path is reachable in this probe
        else
QueueKind rmb QUEUE_CAP  ; 0/1=bank, FE=no-op, FF=end; full 8-bit reg retained
        endc
AppendKind rmb 1
ActiveBank rmb 1
Prepared rmb 1
        endc
        endc
        ifdef OPL_TINY_PROBE
OwnedBlocks rmb 1       ; unused: allocation is rejected before ownership
OwnedMaps rmb 1         ; unused: Close skips ReleaseMemory below
        else
OwnedBlocks rmb 256     ; allocation ownership, never process pointers
OwnedMaps rmb 16        ; physical block+1 for each owned logical slot
        endc
IRQInstalled rmb 1       ; successful registrations only; not mere attempts
TimerInstalled rmb 1
        ifdef OPL_TINY_PROBE
        ; Probe-only padding controls IOMan's static storage request while all
        ; executable paths remain the same silent open/first-allocation test.
        ifdef OPL_PROBE_6
ProbePadding rmb 1324    ; 61 + 1324 = 1385 bytes, six 256-byte pages
        endc
        ifdef OPL_PROBE_5
ProbePadding rmb 1068    ; 1129 bytes, five pages
        endc
        ifdef OPL_PROBE_4
ProbePadding rmb 812     ; 873 bytes, four pages
        endc
        endc
        ifdef IRQ_FAIL_ALLOC
AllocationAttempts rmb 1   ; diagnostic only; production storage unchanged
        endc
        ifdef OPL_PAGED
OPL_Parent rmb 2
OPL_Process rmb 2
OPL_Frame rmb PD.RGS+2
        endc
MemSize equ .
        ifdef OPL_PAGED
        include tools/opl-paged.inc
        else
Entry   lbra Init
        lbra Read
        lbra Unknown
        lbra GetStat
        lbra SetStat
        lbra Term
        endc
Poll    fcb 0,1,10
; System Init: F$IRQ registers packet status/mask/handler/storage; F$VIRQ
; starts with a one-tick countdown. Roll back IRQ if VIRQ fails.
Init
        clr IRQInstalled,u
        clr TimerInstalled,u
        ifdef OPL_OPEN_PROBE
        ; Private physical diagnostic: keep the production-sized storage,
        ; but omit IRQ/VIRQ registration. No sound transaction is reachable:
        ; the first resource request below fails before the player can start.
        clrb
        rts
        endc
        ifdef IRQ_FAIL_INIT
        ; Diagnostic: fail before registering either service. No kernel patch.
        comb
        ldb #E$NoRAM
        rts
        endc
        ifdef IRQ_FAIL_ALLOC
        clr AllocationAttempts,u
        endc
        lda #$80
        sta Packet+Vi.Stat,u
        ldd #1
        std Packet+Vi.Rst,u
        leax Packet+Vi.Stat,u
        tfr x,d
        leax Poll,pcr
        leay IRQ,pcr
        os9 F$IRQ
        lbcs Return
        inc IRQInstalled,u
        ldd #1
        ldx #1
        leay Packet,u
        ifdef IRQ_FAIL_VIRQ
        ; Diagnostic: exercise the real rollback after successful F$IRQ.
        comb
        ldb #E$NoRAM
        else
        os9 F$VIRQ
        endc
        bcc InitTimerReady
        pshs b,cc
        lbsr RemoveIRQ
        puls cc,b,pc
InitTimerReady
        inc TimerInstalled,u
        clrb
        rts
; Stop under saved CC, remove producer before consumer. Return errors to
; IOMan rather than freeing a live registration. D/X/Y/CC scratch, U retained.
Term    ldd Owner,u
        beq TermTimer
        lbsr Stop            ; Init failure never owned audio; do not mute it
TermTimer
        tst TimerInstalled,u
        beq RemoveIRQ
        ldx #0
        leay Packet,u
        os9 F$VIRQ
        lbcs Return
        clr TimerInstalled,u
RemoveIRQ
        tst IRQInstalled,u
        beq RemoveDone
        leax Packet+Vi.Stat,u
        tfr x,d
        ldx #0
        leay IRQ,pcr
        os9 F$IRQ
        bcs Return
        clr IRQInstalled,u
RemoveDone
        clrb
Return  rts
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
; A=status, Y=system path descriptor, U=driver storage. SCF calls SS.Open
; and SS.Close; owner is a system path pointer, not process-local memory.
SetStat cmpa #SS.Open
        ifdef OPL_PAIR_DIAG
        lbeq Open
        else
        ifdef OPL_ASSIST
        lbeq Open
        else
        beq Open
        endc
        endc
        cmpy Owner,u
        lbne Busy
        cmpa #SS.Close
        ifdef OPL_DRIVER
        lbeq Close
        else
        beq Close
        endc
        cmpa #$84
        lbeq AllocateBlock
        cmpa #$85
        lbeq MapBlock
        cmpa #$86
        lbeq ClearBlock
        cmpa #$87
        lbeq FreeBlock
        cmpa #$82
        lbeq Stop
        ifdef OPL_DRIVER
        cmpa #$83
        lbeq PrepareOPL
        cmpa #$88
        lbeq AppendBankOne
        cmpa #$89
        lbeq AppendWait
        cmpa #$8a
        lbeq AppendEnd
        ifdef OPL_PRIME
        cmpa #$8b
        lbeq OPL_PrimeSetup
        endc
        ifdef OPL_ASSIST
        cmpa #$8c
        lbeq OPL_AssistDue
        endc
        ifdef OPL_PAIR_DIAG
        cmpa #$90
        blo PairNotSelected
        cmpa #$93
        lbls AppendPair
PairNotSelected
        endc
        endc
        cmpa #$80
        lbeq Append
        cmpa #$81
        lbne Unknown
        tst State,u
        lbne Busy
        ifdef OPL_DRIVER
        tst Prepared,u
        lbeq Invalid
        endc
        ldd Count,u
        beq Invalid
        pshs cc
        orcc #$50
        ldd #$ffff          ; first serviced callback establishes tick zero
        std Ticks,u
        ifdef OPL_QUIET
        ; System Start, U=owner storage, saved CC above. A stopped worker
        ; may leave a long rest in this same packet. Arm the next clock
        ; before publishing State=1. D goes from -1 to 1, no OS call.
        negd
        std Packet+Vi.Cnt,u
        stb State,u
        else
        lda #1
        sta State,u
        endc
        puls cc
OK      clrb
        rts
Open    ldd Owner,u
        lbne Busy
        ifdef OPL_BLOCK_RING
        lbsr RingOpen
        lbcs Return
        endc
        ifndef GMC_DRIVER
        ifndef OPL_DRIVER
        lbsr ClaimControl
        endc
        endc
        sty Owner,u
        clra
        clrb
        std Ticks,u
        std Count,u
        std Head,u
        ifdef OPL_QUEUE_512
        std Tail,u          ; word indices require separate initialization
        endc
        std Budgets,u
        std Unders,u
        std Last,u
        sta State,u
        ifdef OPL_ASSIST
        sta Deferred,u
        endc
        sta Sealed,u
        ifdef OPL_DRIVER
        sta Prepared,u
        endc
        lbra OK
Close   lbsr Stop
        ifdef OPL_TINY_PROBE
        ; No allocation service can succeed in this diagnostic build.
        ; Production's ReleaseMemory would walk intentionally absent arrays.
        clra
        clrb
        std Owner,u
        rts
        endc
        ifndef GMC_DRIVER
        ifndef OPL_DRIVER
        lbsr ReleaseControl
        endc
        endc
        ifdef OPL_BLOCK_RING
        lbsr RingClose
        lbcs Return
        endc
        lbsr ReleaseMemory
        lbcs Return
        clra
        clrb
        std Owner,u
        rts
; System context: masks only state change and a single mute transaction.
; No OS call or queue loop while masked. Incoming CC restored.
Stop    pshs cc
        orcc #$50
        lda #4
        sta State,u
        ifdef OPL_DRIVER
        puls cc
        tst Prepared,u
        beq StopUnprepared
        lbsr MuteChip       ; each pair has its own bounded mask/slot restore
StopUnprepared
        lbra OK
        else
        ifdef GMC_DRIVER
        lbsr MuteChip
        else
        ldd #$073f
        lbsr WritePSG
        endc
        puls cc
        lbra OK
        endc
        ifdef OPL_DRIVER
; System process context: the producer requests one mode before publishing.
; No reset or routing/PIA change. Silence old voices, then set 4-op mask and
; OPL3 enable. Every WriteOPL pair owns only a short CC/MPI transaction.
PrepareOPL
        tst Prepared,u
        lbne Busy
        tst State,u
        lbne Busy
        ldy PD.RGS,y
        ldx R$X,y
        cmpx #1
        beq PrepareMode
        cmpx #2
        lbne Invalid
PrepareMode
        pshs x
        lbsr ResetOPL
        lbsr MuteChip
        lda #1
        sta ActiveBank,u
        ldd #$0400          ; disable 4-operator connections
        lbsr WriteOPL
        puls x
        clrb
        cmpx #1
        bne PrepareModeWrite
        ldb #1
PrepareModeWrite
        lda #$05           ; bank 1 reg 05 selects OPL3 mode
        lbsr WriteOPL
        inc Prepared,u
        lbra OK
AppendBankOne
        lda #1
        sta AppendKind,u
        lbra AppendLockedEntry
AppendWait
        lda #$fe
        sta AppendKind,u
        lbra AppendLockedEntry
AppendEnd
        lda #$ff
        sta AppendKind,u
        lbra AppendLockedEntry
        ifdef OPL_PAIR_DIAG
; Experimental system-process SetStat $90..$93: two ordinary writes sharing
; deadline R$X; R$Y=first reg:value, R$U=second reg:value. Status low bits
; encode first/second bank respectively. No process pointer or F$Move. Returns
; R$X=1 or 2 accepted and R$Y=0 or the second-append error; carry clear after
; partial acceptance. If the first append fails, R$X=0, carry/B=OS-9 error.
; Each append retains its own bounded saved-CC publication; IRQ can run in
; between. U=driver static, Y=path descriptor; D/X/Y/CC scratch. A terminal
; marker cannot be submitted by this interface. One owner, no forked path.
AppendPair
        suba #$90
        pshs a,y
        anda #2
        lsra
        sta AppendKind,u
        lbsr AppendLockedEntry
        bcs PairFirstFailed
        ldy 1,s
        ldy PD.RGS,y
        ldd R$U,y
        std R$Y,y
        lda ,s
        anda #1
        sta AppendKind,u
        ldy 1,s
        lbsr AppendLockedEntry
        bcs PairPartial
        ldy 1,s
        ldy PD.RGS,y
        ldd #2
        std R$X,y
        clra
        clrb
        std R$Y,y
        leas 3,s
        lbra OK
PairPartial
        ldy 1,s
        ldy PD.RGS,y
        clra
        std R$Y,y
        ldd #1
        std R$X,y
        leas 3,s
        lbra OK
PairFirstFailed
        pshs cc,b
        ldy 3,s
        ldy PD.RGS,y
        clra
        clrb
        std R$X,y
        puls cc,b
        leas 3,s
        rts
        endc
        endc
; Append via caller register image supplied by SCF. No user-pointer copying.
; IRQ never consumes in state0. Each entry: big-endian tick, reg, value.
 ; Append owns the short critical section from validation through publication.
; System context, X/Y/D scratch; U retained. Save incoming CC on every exit.
; Four bytes are copied before Count; no OS call or PSG write while masked.
; Modular forward deadlines must differ by less than 32768 ticks. Producer
; inserts FE no-op records during long silences to preserve this bound.
Append
        ifdef OPL_DRIVER
        clr AppendKind,u
AppendLockedEntry
        endc
        ifdef OPL_BLOCK_RING
        include tools/opl-block-ring.inc
        else
        pshs cc
        orcc #$50
AppendLocked
        lda State,u
        cmpa #1
        bhi AppendBusy
        tst Sealed,u
        bne AppendBusy
        ldd Count,u
        cmpd #QUEUE_CAP
        bhs AppendBusy
        ldy PD.RGS,y
        ldd R$X,y
        subd Last,u
        bmi AppendInvalid
        lda R$Y,y
        ifdef OPL_DRIVER
        lda AppendKind,u
        bra Valid
        else
        cmpa #$fe
        bhs Valid
        ifdef GMC_DRIVER
        tsta
        bne AppendInvalid
        else
        cmpa #13
        bhi AppendInvalid
        endc
        endc
Valid   ldd R$X,y
        std Last,u
        ifdef OPL_QUEUE_512
        ldd Tail,u
        else
        clra
        ldb Tail,u
        endc
        lslb
        rola
        lslb
        rola
        leax Queue,u
        leax d,x
        ldd R$X,y
        std ,x
        ldd R$Y,y
        std 2,x
        ifdef OPL_DRIVER
        ; B-indexed offsets are signed on 6809. Promote Tail to D before
        ; indexing the 256-byte sidecar, including indices 128..255.
        ifdef OPL_QUEUE_512
        ldd Tail,u
        else
        clra
        ldb Tail,u
        endc
        leax QueueKind,u
        leax d,x
        lda AppendKind,u
        sta ,x
        endc
        ifdef OPL_DRIVER
        lda AppendKind,u
        endc
        cmpa #$ff
        bne Publish
        inc Sealed,u
Publish
        ifdef OPL_QUEUE_512
        ; System context inside the existing bounded append critical section.
        ; D/CC scratch; Count is published only after bytes and tag are valid.
        ldd Tail,u
        addd #1
        ifdef OPL_QUEUE_1024
        anda #3             ; modulo 1024
        else
        ifdef OPL_QUEUE_768
        cmpa #3
        blo PublishWordIndex
        clra
        clrb
PublishWordIndex
        else
        anda #1             ; modulo 512
        endc
        endc
        std Tail,u
        else
        inc Tail,u
        ifdef OPL_DRIVER
        lda Tail,u
        cmpa #QUEUE_CAP
        blo PublishCount
        clr Tail,u
PublishCount
        endc
        endc
        ldd Count,u
        addd #1
        std Count,u
AppendUnlock
        puls cc
        lbra OK
AppendBusy
        puls cc
        lbra Busy
AppendInvalid
        puls cc
        lbra Invalid
        endc
; Atomic status snapshot: <=4 data word accesses plus register-frame stores.
GetStat
        ; OPL_Call exposes only Status (B=0). Omit the unreachable SCF
        ; diagnostics in this experiment to stay within the same ten pages.
        ifndef OPL_QUIET
        cmpa #$80
        beq Status
        ifdef OPL_DEADLINE_DIAG
        ; System process context, experimental OPL build only. Return the
        ; current service tick and last published deadline in caller frame;
        ; saved-CC snapshot is bounded to two word loads/stores, no OS calls.
        ; It is a horizon, not a guarantee that the producer will run.
        cmpa #$82
        beq DeadlineStatus
        endc
        cmpa #$81
        lbne Unknown
        ldy PD.RGS,y
        pshs cc
        orcc #$50
        ldd Budgets,u
        std R$X,y
        ldd Unders,u
        bra StoreY
        endc
Status  ldy PD.RGS,y
        pshs cc
        orcc #$50
        clra
        ldb State,u
        std R$X,y
        ifdef OPL_WORKER_WAIT
        ; Private service only. Include the remaining VIRQ ticks in D.
        ; Two extra word accesses under the same saved CC. The worker
        ; treats this as a hint and never changes the packet itself.
        ldd Packet+Vi.Cnt,u
        std R$D,y
        endc
        ldd Count,u
StoreY  std R$Y,y
        puls cc
        lbra OK
        ifdef OPL_DEADLINE_DIAG
DeadlineStatus
        ldy PD.RGS,y
        pshs cc
        orcc #$50
        ldd Ticks,u
        std R$X,y
        ldd Last,u
        std R$Y,y
        puls cc
        lbra OK
        endc
; IRQ entry U=driver storage, system map installed by kernel poll dispatcher.
; Budget counts register/value transactions, not unbounded groups.
; Handler wall time is measured externally before accepting its budget.
IRQ     lda #$80
        sta Packet+Vi.Stat,u
        lda State,u
        cmpa #1
        lbne OK
        ldd Ticks,u
        addd #1
        std Ticks,u
        ifdef OPL_ASSIST
        clr Deferred,u
        endc
        lda #IRQ_BUDGET
        sta Limit,u
        ifdef OPL_DENSE
        include tools/opl-dense.inc
        else
Next    ldd Count,u
        beq Underrun
        ifdef OPL_BLOCK_RING
        lbsr RingPeek
        ldd Ticks,u
        subd ,x
        lbmi OK
        lda 4,x
        else
        ifdef OPL_QUEUE_512
        ldd Head,u
        else
        clra
        ldb Head,u
        endc
        lslb
        rola
        lslb
        rola
        leax Queue,u
        leax d,x
        ldd Ticks,u
        subd ,x
        lbmi OK
        lda 2,x
        ifdef OPL_DRIVER
        pshs x
        ; The same unsigned index rule applies to the IRQ Head lookup.
        ifdef OPL_QUEUE_512
        ldd Head,u
        else
        clra
        ldb Head,u
        endc
        leax QueueKind,u
        leax d,x
        lda ,x
        puls x
        endc
        endc
        cmpa #$ff
        beq Complete
        tst Limit,u
        beq Budget
        dec Limit,u
        cmpa #$fe
        beq Consume
        ifdef OPL_DRIVER
        sta ActiveBank,u
        endc
        ldd 2,x
        ifdef OPL_DRIVER
        lbsr WriteOPL
        else
        lbsr WritePSG
        endc
Consume
        ifdef OPL_DRIVER
        lbsr AdvanceHeadCount
        else
        inc Head,u
        ldd Count,u
        subd #1
        std Count,u
        endc
        bra Next
        endc
Budget  ldd Budgets,u
        addd #1
        std Budgets,u
        ifdef OPL_ASSIST
        inc Deferred,u
        endc
        lbra OK
Underrun
        tst Limit,u
        beq Budget
        ldd Unders,u
        addd #1
        std Unders,u
        lda #3
        bra EndPlay
Complete
        tst Limit,u
        beq Budget
        ifdef OPL_DRIVER
        lbsr AdvanceHeadCount
        else
        inc Head,u
        ldd Count,u
        subd #1
        std Count,u
        endc
        lda #2
EndPlay sta State,u
        ifdef OPL_DRIVER
        lbsr MuteChip
        else
        ifdef GMC_DRIVER
        lbsr MuteChip
        else
        ldd #$073f
        lbsr WritePSG
        endc
        endc
        lbra OK
        ifdef OPL_DRIVER
; IRQ or exclusive SCF consumer: one index/count update for an OPL write or the
; terminal record. U=driver storage; D and CC scratch. No OS call or mask.
; Each ring wraps explicitly. Count publishes/dequeues atomically
; under the interrupt context established by the caller.
AdvanceHeadCount
        ifdef OPL_BLOCK_RING
        ifdef OPL_READ_CACHE
        ; RingRead already points beyond the copied group. Only now does
        ; one slot become reusable by the producer.
        dec CacheLeft,u
        ldd CacheNext,u
        addd #5
        std CacheNext,u
        else
        ldd RingRead,u
        addd #5
        cmpd #RingEnd
        blo RingHead
        ifdef OPL_TWO_BLOCKS
        eim #1,ReadBank,u
        endc
        ldd #RingBase
RingHead std RingRead,u
        endc
        else
        ifdef OPL_QUEUE_512
        ; IRQ context: bounded 16-bit wrap, no calls, sleep or allocation.
        ; U=driver storage, D/CC scratch. Consumer owns Head and Count.
        ldd Head,u
        addd #1
        ifdef OPL_QUEUE_1024
        anda #3             ; modulo 1024
        else
        ifdef OPL_QUEUE_768
        cmpa #3
        blo HeadWordIndex
        clra
        clrb
HeadWordIndex
        else
        anda #1             ; modulo 512
        endc
        endc
        std Head,u
        else
        inc Head,u
        lda Head,u
        cmpa #QUEUE_CAP
        blo HeadCount
        clr Head,u
HeadCount
        endc
        endc
        ldd Count,u
        subd #1
        std Count,u
        rts
        endc
; Scalar resource services, system process context only. Each successful OS
; call is recorded before returning to user state, so a fatal signal cannot
; strand an unrecorded allocation. No IRQ mask or handler use. IOMan storage
; owns bookkeeping; the caller never passes a process-local data pointer.
; $84 allocates one 8 KiB block, returning X. $85 maps owned block X, returns
; Y=logical base. $86 clears logical base X. $87 frees unmapped owned block X.
AllocateBlock
        ifdef OPL_OPEN_PROBE
        ; A successful I$Open advances cctodbg to stage 6. Stop there without
        ; allocating RAM or touching hardware, so the probe is safe to repeat.
        comb
        ldb #E$NoRAM
        rts
        endc
        ifdef IRQ_FAIL_ALLOC
        ; Diagnostic: one real block can be owned before the next request
        ; fails. This exercises cleanup without starving unrelated processes.
        inc AllocationAttempts,u
        lda AllocationAttempts,u
        cmpa #2
        blo AllocateAllowed
        comb
        ldb #E$NoRAM
        rts
AllocateAllowed
        endc
        ldy PD.RGS,y
        pshs y
        ldb #1
        os9 F$AllRAM
        bcs ResourceReturn
        tfr d,x
        leay OwnedBlocks,u
        tfr x,d
        leay d,y
        lda #1
        sta ,y
        ldy ,s
        stx R$X,y
        clrb
ResourceReturn
        puls y,pc
MapBlock
        ldy PD.RGS,y
        ldx R$X,y
        cmpx #256
        lbhs Invalid
        tfr x,d
        leax OwnedBlocks,u
        lda d,x
        lbeq Invalid
        ldx R$X,y
        pshs y,u
        ldb #1
        os9 F$MapBlk
        bcs MapError
        tfr u,x
        puls u,y
        stx R$Y,y
        tfr x,d
        lsra
        lsra
        lsra
        lsra
        leax OwnedMaps,u
        leax a,x
        ldd R$X,y
        addd #1
        std ,x
        lbra OK
MapError
        puls u,y,pc
ClearBlock
        ldy PD.RGS,y
        ldx R$X,y
        tfr x,d
        tstb
        lbne Invalid
        bita #$1f
        lbne Invalid
        lsra
        lsra
        lsra
        lsra
        leay OwnedMaps,u
        leay a,y
        ldd ,y
        lbeq Invalid
        pshs y,u
        tfr x,u
        ldb #1
        os9 F$ClrBlk
        puls u,y
        lbcs MemoryReturn
        clra
        clrb
        std ,y
        lbra OK
FreeBlock
        ldy PD.RGS,y
        ldx R$X,y
        cmpx #256
        lbhs Invalid
        leay OwnedBlocks,u
        tfr x,d
        leay d,y
        tst ,y
        lbeq Invalid
        pshs x,y
        tfr x,d
        addd #1
        ldx #8
        leay OwnedMaps,u
FreeCheck
        cmpd ,y++
        beq FreeBusy
        leax -1,x
        bne FreeCheck
        puls x,y
        pshs y
        ldb #1
        os9 F$DelRAM
        puls y
        lbcs MemoryReturn
        clr ,y
        lbra OK
FreeBusy
        puls x,y
        lbra Busy
; Close runs for the owning path, including F$Exit's path cleanup. Remove all
; recorded mappings through F$ClrBlk before freeing any allocation. The same
; current process owns these mappings; this exclusive path is never forked.
; On an OS error retain ownership/storage instead of freeing mapped RAM.
ReleaseMemory
        ldx #0
ReleaseMapNext
        leay OwnedMaps,u
        tfr x,d
        ldd d,y
        beq ReleaseMapSkip
        pshs x,u
        tfr x,d
        lsrb
        rora
        lsrb
        rora
        lsrb
        rora
        lsrb
        rora
        tfr d,u
        ldb #1
        os9 F$ClrBlk
        puls u,x
        lbcs MemoryReturn
        leay OwnedMaps,u
        tfr x,d
        leay d,y
        clra
        clrb
        std ,y
ReleaseMapSkip
        leax 2,x
        cmpx #16
        blo ReleaseMapNext
        ldx #0
ReleaseBlockNext
        leay OwnedBlocks,u
        tfr x,d
        tst d,y
        beq ReleaseBlockSkip
        pshs x
        ldb #1
        os9 F$DelRAM
        puls x
        lbcs MemoryReturn
        leay OwnedBlocks,u
        tfr x,d
        clr d,y
ReleaseBlockSkip
        leax 1,x
        cmpx #256
        blo ReleaseBlockNext
        clrb
MemoryReturn rts

; System ownership transaction, bounded and saved-CC. Open captures control
; before user setup; Close restores it even after forced process termination.
; No OS calls; preserve X/Y/U, live MPI selection and incoming interrupt masks.
        ifndef GMC_DRIVER
        ifndef OPL_DRIVER
ClaimControl
        pshs cc
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$fc
        ora #1
        sta >$ff7f
        lda >$ff5d
        sta PreviousControl,u
        bra ControlReturn
ReleaseControl
        pshs cc
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$fc
        ora #1
        sta >$ff7f
        lda PreviousControl,u
        sta >$ff5d
ControlReturn
        puls a
        sta >$ff7f
        puls cc,pc
        endc
; D=register/value; preserve X/Y/U and live MPI. IRQ already masks IRQ; save
; and restore CC to also bound FIRQ during selection. Same select/data spacing
; as the existing player. Changes only SCS bits, never CART/audio routing.
        endc
        ifdef OPL_DRIVER
; System process context only, before publishing any events. A read at
; Mega Mini virtual slot 5 $FF54 triggers YMF262 initial clear. Preserve
; incoming CC, D and the entire live MPI selection; no OS call while masked.
; The two long never-branches leave a short post-reset bus settling interval.
ResetOPL
        ifdef OPL_TRACE
        rts                 ; host-only parser trace never touches hardware
        else
        pshs cc,d
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$f0
        ora #4
        sta >$ff7f
        lda >$ff54
        lbrn ResetOPL
        lbrn ResetOPL
        puls a
        sta >$ff7f
        puls cc,d,pc
        endc
; D=full 8-bit register/value, ActiveBank=0/1. IRQ or system process
; context; preserve live MPI, CTS bits, and incoming masks. Select virtual
; SCS slot 5 with low nibble 4. The two long never-branches after address
; and data provide >32 YMF262 master clocks at nominal 14.318 MHz.
WriteOPL
        ifdef OPL_TRACE
        ; Diagnostic build only. Host taps observe D/ActiveBank at entry.
        ; Standard MAME has no Mega Mini OPL; never touch fake FF50 ports.
        rts
        else
        ifdef OPL_DENSE
; Setup and assist use ActiveBank. Y is scratch in both callers.
; Mute already knows its port. Preserve D so both banks can use it.
        ldy #$ff50
        tst ActiveBank,u
        beq OPL_WritePort
        leay 2,y
OPL_WritePort
        pshs cc,d
        orcc #$50
        OPL_Pair 1,s          ; saved D just above CC on the system stack
        puls cc,d,pc
        else
        pshs cc,d
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$f0
        ora #4
        sta >$ff7f
        tst ActiveBank,u
        bne WriteOPLBankOne
        lda 2,s             ; saved register (MPI, CC, A, B on stack)
        sta >$ff50
        lbrn WriteOPL
        lbrn WriteOPL
        ldb 3,s             ; saved value
        stb >$ff51
        bra WriteOPLDone
WriteOPLBankOne
        lda 2,s
        sta >$ff52
        lbrn WriteOPL
        lbrn WriteOPL
        ldb 3,s
        stb >$ff53
WriteOPLDone
        lbrn WriteOPL
        lbrn WriteOPL
        puls a
        sta >$ff7f
        puls cc,d,pc
        endc
        endc
; Stop/EOF clears rhythm and all eighteen key-on bits. Each pair owns
; its own brief mask; no OS call or process-local read occurs here.
        ifdef OPL_DENSE
; System process or terminal IRQ. Preserve D/X/Y/U/W, flags scratch.
; Keep all 55 writes in their original order. Sharing the two-bank
; sequence saves room in the ten-page service and shortens the mute.
MuteChip
        pshs x,y,d
        pshsw
        leax MuteRelease,pcr
        ldw #18
MuteReleaseNext
        lda ,x+
        ldb #$0f
        bsr OPL_MuteBoth
        decw
        bne MuteReleaseNext
        ldy #$ff50
        ldd #$bd00
        bsr OPL_WritePort
        ldd #$b000
MuteNext
        bsr OPL_MuteBoth
        inca
        cmpa #$b9
        bne MuteNext
        pulsw
        puls d,x,y,pc
OPL_MuteBoth
        ldy #$ff50
        bsr OPL_WritePort
        leay 2,y
        bra OPL_WritePort
        else
MuteChip
        pshs x,y,d
        leax MuteRelease,pcr
        ldy #18
MuteReleaseNext
        lda ,x+
        ldb #$0f          ; fastest release in both operator banks
        clr ActiveBank,u
        lbsr WriteOPL
        lda #1
        sta ActiveBank,u
        lda -1,x
        lbsr WriteOPL
        leay -1,y
        bne MuteReleaseNext
        clr ActiveBank,u
        ldd #$bd00
        lbsr WriteOPL
        ldx #$b0
MuteNext
        tfr x,d
        tfr b,a
        clrb
        clr ActiveBank,u
        lbsr WriteOPL
        lda #1
        sta ActiveBank,u
        tfr x,d
        tfr b,a
        clrb
        lbsr WriteOPL
        leax 1,x
        cmpx #$b9
        bne MuteNext
        puls d,y,x,pc
        endc
MuteRelease
        fcb $80,$83,$81,$84,$82,$85,$88,$8b,$89
        fcb $8c,$8a,$8d,$90,$93,$91,$94,$92,$95
        else
        ifdef GMC_DRIVER
; System/IRQ context: D=00:raw command. Select GMC SCS slot 1 only for
; one write, then restore live MPI and CC. Preserve D/X/Y/U. No OS call.
WritePSG
        pshs cc,d
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$fc
        sta >$ff7f
        ldb 3,s
        stb >$ff41
        lbrn WritePSG
        lbrn WritePSG
        puls a
        sta >$ff7f
        puls cc,d,pc
; Four individual attenuation latches; preserve ordering and live MPI.
MuteChip
        ldd #$009f
        bsr WritePSG
        ldd #$00bf
        bsr WritePSG
        ldd #$00df
        bsr WritePSG
        ldd #$00ff
        lbra WritePSG
        else
WritePSG
        pshs cc,d
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$fc
        ora #1
        sta >$ff7f
        ldd 2,s
        sta >$ff5e
        lbrn WritePSG
        stb >$ff5f
        puls a
        sta >$ff7f
        puls cc,d,pc
        endc
        endc
        ifdef OPL_PAGED
OPL_Data equ *
OPL_Bytes equ OPL_Data-OPL_Code
OPL_Size equ OPL_Bytes+MemSize
        ifdef OPL_DENSE
        ifgt OPL_Size-10*256
        error Dense playback must fit the existing ten pages
        endc
        endc
        endc
        emod
End     equ *

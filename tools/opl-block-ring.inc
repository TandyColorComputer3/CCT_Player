; HD6309 EOU research only. Physical blocks buy lookahead without
; charging IOMan 8 KiB of static data. Entry from AppendLockedEntry in
; SCF system process context, Y=path, U=driver. D/X/Y/CC scratch.
; Single writer. The IRQ can only reduce Count until we publish.
; Path frame X=16-bit deadline, Y=register:value. Byte five is bank 0/1,
; $FE for a gap or $FF for the end. U preserved. Carry clear on success,
; carry set with B=E$DevBsy if unavailable or E$BMode on backward time.
RingBase equ $a000
        ifdef OPL_TWO_BLOCKS
RingBlocks equ 2
        else
RingBlocks equ 1
        endc
RingCapacity equ 1600*RingBlocks
RingEnd equ RingBase+5*1600
RingSlot equ $ffa5
        tst Sealed,u
        lbne Busy
        ldd Count,u
        cmpd #RingCapacity
        lbhs Busy
        ldy PD.RGS,y
        ldd R$X,y
        subd Last,u
        lbmi Invalid
        ldd R$X,y
        std WriteEvent,u
        ldd R$Y,y
        std WriteEvent+2,u
        lda AppendKind,u
        sta WriteEvent+4,u
        leax WriteEvent,u
        ldy RingWrite,u
        ifdef OPL_TWO_BLOCKS
        ldb WriteBank,u
        endc
        lbsr RingCopy
        cmpy #RingEnd
        blo RingPublish
        ifdef OPL_TWO_BLOCKS
        eim #1,WriteBank,u
        endc
        ldy #RingBase
; Recheck state in case the IRQ emptied the queue during the copy. Publish
; the write cursor, last timestamp, seal and count under saved CC.
RingPublish
        pshs cc
        orcc #$50
        lda State,u
        cmpa #1
        bhi RingStopped
        sty RingWrite,u
        ldd WriteEvent,u
        std Last,u
        lda AppendKind,u
        cmpa #$ff
        bne RingCount
        inc Sealed,u
RingCount
        ldd Count,u
        addd #1
        std Count,u
        puls cc
        ifdef OPL_ASSIST
        tst Deferred,u
        lbne OPL_AssistDue
        endc
        lbra OK
RingStopped
        puls cc
        lbra Busy

; System Open: reject overlap of transfer code or driver data with the
; system slot used below. F$AllRAM B=block count returns D=first
; contiguous block or carry/B. A single allocation simplifies rollback.
; Preserve Y (owner path) and U. D/X scratch. Reserve the exclusive path
; across the allocation and undo the reservation on failure. No IRQ
; consumes until Start. Open initializes Count and State on success.
RingOpen
        leax RingMapped,pcr
        cmpx #$c000
        bhs RingCheckData
        leax RingRestored,pcr
        cmpx #RingBase
        lbhi Invalid
RingCheckData
        cmpu #$c000
        bhs RingAllocate
        leax MemSize,u
        cmpx #RingBase
        lbhi Invalid
RingAllocate
        sty Owner,u
        pshs y
        ldb #RingBlocks
        os9 F$AllRAM
        puls y
        bcc RingReady
        ldx #0
        stx Owner,u
        rts
RingReady
        std RingBlock,u
        ifdef OPL_READ_CACHE
        clr CacheLeft,u
        endc
        ifdef OPL_TWO_BLOCKS
        clr ReadBank,u
        clr WriteBank,u
        endc
        ldd #RingBase
        std RingRead,u
        std RingWrite,u
        clrb
RingReturn rts

; System Close after Stop. F$DelRAM X=first block B=count. U preserved, D/X scratch.
; B/carry report failure and retain the cursor. Zero means already freed.
RingClose
        ldx RingWrite,u
        beq RingClosed
        ldx RingBlock,u
        ldb #RingBlocks
        os9 F$DelRAM
        bcs RingReturn
        clra
        clrb
        std RingWrite,u
RingClosed
        clrb
        rts

; IRQ, startup before Start, or SCF assist with IRQ/FIRQ masked.
; U=driver, Count>0. X returns one private event. D/Y/CC scratch, U/W
; preserved. No OS call. Never read unpublished slots or cross a bank
; boundary. Count includes all unconsumed copies.
RingPeek
        ifdef OPL_READ_CACHE
        tst CacheLeft,u
        bne RingCached
        ldx RingRead,u
        leay ReadEvent,u
        sty CacheNext,u
        ifdef OPL_DENSE
; A short tail would otherwise need up to seven individual mappings.
; D = min(cache capacity, records left in bank, committed count).
; Divide only for the final 1..7 records of a bank. X is record aligned.
        ldd #CacheRecords
        cmpx #RingEnd-5*CacheRecords
        bls RingCheckCount
        ldd #RingEnd
        subr x,d
        divd #5
        clra
RingCheckCount
        cmpd Count,u
        bls RingBatch
        ldd Count,u
RingBatch
        tfr b,a
        else
        lda #1
        cmpx #RingEnd-5*CacheRecords
        bhi RingFill
        ldd #CacheRecords
        cmpd Count,u
        bls RingBatch
        lda #1
        bra RingFill
RingBatch
        lda #CacheRecords
RingFill
        endc
        sta CacheLeft,u
        ldb #5
        mul
        pshsw
        tfr d,w
        ifdef OPL_TWO_BLOCKS
        ldb ReadBank,u
        endc
        bsr RingTransfer
        pulsw
        cmpx #RingEnd
        blo RingSaveRead
        ifdef OPL_TWO_BLOCKS
        eim #1,ReadBank,u
        endc
        ldx #RingBase
RingSaveRead
        stx RingRead,u
RingCached
        ldx CacheNext,u
        rts
        else
        ldx RingRead,u
        leay ReadEvent,u
        ifdef OPL_TWO_BLOCKS
        ldb ReadBank,u
        endc
        bsr RingCopy
        leax ReadEvent,u
        rts
        endc

; SCF or IRQ system context only. X=source, Y=destination. Exactly one
; lies in slot 5. For two blocks B=bank offset 0 or 1, never an absolute
; block supplied by the caller process. X/Y advance by W, D scratch,
; W/U/CC preserved. The producer always copies five bytes.
; Follow Krn F$Move: restore system DAT byte 11 before touching S, even
; when S is in the window. No call or stack access while mapped. Mask
; covers two pointer reads, the mapping pair and a TFM of 5 or 40 bytes.
RingCopy
        pshs cc
        pshsw
        ldw #5
        ifdef OPL_READ_CACHE
        bsr RingTransfer
        pulsw
        puls cc,pc
; W=byte count. The caller preserves W. Restore entry CC before return.
RingTransfer
        pshs cc
        endc
        orcc #$50
        pshs x
        ldx >D.SysDAT
        lda 11,x
        puls x
        ifdef OPL_TWO_BLOCKS
        addb RingBlock+1,u
        else
        ldb RingBlock+1,u
        endc
RingMapped
        stb >RingSlot
        tfm x+,y+
        sta >RingSlot
RingRestored
        ifndef OPL_READ_CACHE
        pulsw
        endc
        puls cc,pc

        ifdef OPL_PRIME
; SetStat $8B, SCF process context only. U=driver, Y=owner path.
; Return X=1 in the caller frame if it can request another group, X=0
; when the next write belongs to timed playback. D/X/Y/CC scratch, U
; preserved. Carry/B reports a busy driver or an unprepared chip.
; While State=0 the IRQ never touches this queue. Keep one entry for
; Start and stop before any timed event, marker or possible note.
; Each WriteOPL masks only its own MPI transaction. At most 16 per call.
OPL_PrimeSetup
        tst State,u
        lbne Busy
        tst Prepared,u
        lbeq Invalid
        ldy PD.RGS,y
        pshs y
        lda #16
        sta Limit,u
OPL_PrimeNext
        ldd Count,u
        cmpd #1
        bls OPL_PrimeDone
        lbsr RingPeek
        ldd ,x
        bne OPL_PrimeDone
        lda 4,x
        cmpa #1
        bhi OPL_PrimeDone
        sta ActiveBank,u
        ldd 2,x
        cmpa #$bd            ; rhythm mode enable
        beq OPL_PrimeKey
        cmpa #$b0
        blo OPL_PrimeWrite
        cmpa #$b8            ; melodic key-on, either bank
        bhi OPL_PrimeWrite
OPL_PrimeKey
        bitb #$20
        bne OPL_PrimeDone
OPL_PrimeWrite
        lbsr WriteOPL
        lbsr AdvanceHeadCount
        dec Limit,u
        bne OPL_PrimeNext
        ldx #1
        bra OPL_PrimeReturn
OPL_PrimeDone
        ldx #0
OPL_PrimeReturn
        puls y
        stx R$X,y
        lbra OK
        endc

        ifdef OPL_ASSIST
; System process, owner only. Enter after append or during drain via
; SetStat $8C (sealed status in the worker wait experiment).
; U=driver, D/X/Y/CC scratch, carry clear. No OS calls.
; IRQ delivers each scheduled tick. After it defers work, help with up to 16 due
; writes. The IRQ can run between records, so check state and deadline
; anew each time. Mask at most one peek, one MPI pair and one dequeue.
; Leave the final entry, gaps, end marker and underrun handling to IRQ.
OPL_AssistDue
        lda #16
        pshs a
OPL_AssistNext
        pshs cc
        orcc #$50
OPL_AssistLocked
        tst Deferred,u
        beq OPL_AssistDone
        lda State,u
        cmpa #1
        bne OPL_AssistDone
        ldd Count,u
        cmpd #1
        bls OPL_AssistDone
        lbsr RingPeek
        ldd Ticks,u
        subd ,x
        ifdef OPL_QUIET
        ; When assist has caught up, avoid waking IRQ just to discover
        ; the rest. The same saved CC protects this and clearing Deferred.
        bpl OPL_AssistReady
        lbsr OPL_ArmQuiet
        bra OPL_AssistDone
OPL_AssistReady
        else
        bmi OPL_AssistDone
        endc
        lda 4,x
        cmpa #1
        bhi OPL_AssistDone
        sta ActiveBank,u
        ldd 2,x
        lbsr WriteOPL
        lbsr AdvanceHeadCount
OPL_AssistRelease
        puls cc
        dec ,s
        bne OPL_AssistNext
        leas 1,s
        lbra OK
OPL_AssistDone
        clr Deferred,u
        puls cc
        leas 1,s
        lbra OK
        endc

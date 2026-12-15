; System IRQ or WriteOPL. Y=bank port, operands are the byte offset and
; base register of the register/value pair. D/CC scratch. Caller
; holds IRQ/FIRQ masks. Keep both delay pairs and restore the whole
; MPI byte in B before any other work. Inline to avoid a subroutine
; round trip on every write of a burst or the 55-pair terminal mute.
OPL_Pair macro
port@   ldb >$ff7f
        tfr b,a
        anda #$f0
        ora #4
        sta >$ff7f
        lda \1,\2
        sta ,y
        lbrn port@
        lbrn port@
        lda \1+1,\2
        sta 1,y
        lbrn port@
        lbrn port@
        stb >$ff7f
        endm

; Constrain this timing experiment to its measured driver and caps.
        ifndef OPL_LOW
        error OPL_DENSE needs the low-placement installer
        endc
        ifdef OPL_TRACE
        error OPL_DENSE uses live MPI writes
        endc
        ifne IRQ_BUDGET-16
        ifne IRQ_BUDGET-26
        error OPL_DENSE requires 16 or 26 records
        endc
        endc

; HD6309, system IRQ only. U=driver, Limit=remaining record budget.
; D/X/Y/CC scratch, W and U preserved. No OS calls or waits. Only the
; IRQ consumes while it runs, so X can walk the cache and W can count
; all remaining records. Publish both before giving the process a turn.
; On the two measured dense VGMs the 26-record cap reached 2.60 ms
; from IRQ to OK, compared with 2.73 ms for the 16-record control.
; The dispatcher enters with IRQ/FIRQ masked on this EOU kernel. Keep
; both masked for the bounded callback and restore entry CC on exit.
        pshs cc
        orcc #$50
        pshsw
        ldw Count,u
OPL_IRQFill
        tstw
        beq OPL_IRQEmpty
        lbsr RingPeek        ; X=first committed record, preserves W
OPL_IRQNext
        ldd Ticks,u
        subd ,x              ; signed difference across tick wrap
        bmi OPL_IRQWait
        dec Limit,u
        bmi OPL_IRQFull      ; no budget left for this due record
        lda 4,x
        cmpa #$fe
        bhs OPL_IRQMarker
        ldy #$ff50
        tsta
        beq OPL_IRQPort
        leay 2,y
OPL_IRQPort
        OPL_Pair 2,x         ; read the pair after the 16-bit deadline
OPL_IRQConsume
        leax 5,x
        decw
        dec CacheLeft,u
        bne OPL_IRQNext
        stw Count,u          ; RingPeek must see the new count on refill
        bra OPL_IRQFill
OPL_IRQMarker
        beq OPL_IRQConsume   ; $FE gap consumes one record
; A 25-write burst followed by all 55 mute writes took 5.29 ms.
; Let at most four records share the mute callback. Otherwise leave
; $FF at the head for the next IRQ (one extra tick at most). The
; process helper never takes the final entry. Explicit stop skips this path.
OPL_IRQEnd
        inc Limit,u          ; Complete checks before consuming the marker
        lda Limit,u
        cmpa #IRQ_BUDGET-4
        blo OPL_IRQFull
        bsr OPL_IRQSave
        pulsw
        puls cc
        lbra Complete
OPL_IRQEmpty
        pulsw
        puls cc
        lbra Underrun
OPL_IRQFull
        bsr OPL_IRQSave
        pulsw
        puls cc
        bra Budget
OPL_IRQWait
        ifdef OPL_QUIET
        bsr OPL_ArmQuiet
        endc
        bsr OPL_IRQSave
        pulsw
        puls cc
        lbra OK
OPL_IRQSave
        stx CacheNext,u
        stw Count,u
        rts

        ifdef OPL_QUIET
; IRQ or masked system assist. D=current tick minus the first future
; deadline at X, U=driver. Only D/CC change. Clock already reloaded
; Vi.Cnt from Vi.Rst=1. Replace just this countdown, never its reload.
; The producer can only append behind X. Both callers leave Deferred
; clear before unmasking, so no other consumer can advance the head.
; At tick 10, due 14, arm four and seed 13. IRQ increments to 14 on
; wake, including across $FFFF. Ticks is private until then. No loops
; or OS calls. Stop mutes directly. Start resets both words.
OPL_ArmQuiet
        negd
        std Packet+Vi.Cnt,u
        ldd ,x
        decd
        std Ticks,u
        rts
        endc

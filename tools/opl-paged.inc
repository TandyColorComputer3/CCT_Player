; Stock EOU experiment. The temporary SCF module is linked into the
; last free system DAT slot. Move playback to ordinary system pages so
; I$Close can detach this module and give the slot back to F$SRqMem.
; No module directory, allocator or interrupt vector edits.
        include tools/opl-paged.def
; Both startup and playback must clear the same two entries. The signed
; displacement in this four-byte F$SSvc table points to zero. System
; state only, preserve U and propagate carry/B from the kernel.
OPL_Unpublish macro
        leas -4,s
        leay ,s
        lda #OPL_Service
        sta ,y
        lda #$80
        sta 3,y
        leax 3,y
        clrd
        subr x,d
        std 1,y
        os9 F$SSvc
        leas 4,s
        endm

Entry   lbra OPL_NoOp
        lbra Unknown
        lbra Unknown
        lbra Unknown
        lbra OPL_BootStat
        lbra OPL_NoOp
OPL_NoOp
        clrb
        rts

; SCF SetStat, system process context. A=code, U=IOMan storage, Y=path.
; Preserve U/Y/W. D/X/CC scratch. Return carry/B on failure. The private
; request is intentional, opening the path alone installs nothing.
OPL_BootStat
        cmpa #SS.Open
        beq OPL_NoOp
        cmpa #SS.Close
        beq OPL_NoOp
        cmpa #OPL_Install
        lbne Unknown
        pshs u,y
        pshsw
        lbsr OPL_CheckFree
        ifdef OPL_LOW
        lbcs OPL_BootExit
        include tools/opl-low.inc
        else
        bcs OPL_BootExit
        ldd #OPL_Size
        os9 F$SRqMem          ; contiguous system pages, U=base
        bcs OPL_BootExit
        pshs u
        leax OPL_Code,pcr
        tfr u,y
        ldw #OPL_Bytes
        tfm x+,y+             ; position independent code, interrupts on
        leax OPL_Zero,pcr
        ldw #MemSize
        tfm x,y+              ; private state immediately follows code
        leax OPL_Begin-OPL_Code,u
        jsr ,x                ; register IRQ only at its final address
        puls u
        bcc OPL_BootExit
        pshs cc,b
; If a kernel rollback itself failed, leave the pages pinned rather
; than invalidate a registered callback. This requires a fresh boot.
        tst OPL_Bytes+IRQInstalled,u
        bne OPL_KeepPages
        tst OPL_Bytes+TimerInstalled,u
        bne OPL_KeepPages
        ldd #OPL_Size
        os9 F$SRtMem          ; setup failed before publication
OPL_KeepPages
        puls cc,b
        endc
OPL_BootExit
        pulsw
        puls u,y,pc
OPL_Zero fcb 0

; From here to OPL_Data all calls and constants are relative to this copy.
OPL_Code
OPL_Table
        fcb OPL_Service
        fdb OPL_Call-*-2
        fcb $80
OPL_CheckFree
        ldx <D.UsrDis
        ldd OPL_Service*2,x
        lbne Busy
        ldx <D.SysDis
        ldd OPL_Service*2,x
        lbne Busy
        clrb
        rts

; System process startup, U=code base. Returns C/B, other regs scratch.
; Init and Open retain the ordinary IRQ, VIRQ and ring rollback paths.
; Only the successful owner may call the extension. Nothing is published
; until the ring and the two registrations are live.
OPL_Begin
        leau OPL_Data,pcr
        ldd <D.Proc
        std OPL_Parent,u
        lbsr Init
        bcs OPL_BeginDone
        leay OPL_Frame,u
        lbsr Open
        bcs OPL_Unregister
        bsr OPL_CheckFree
        bcs OPL_Undo
        leay OPL_Table,pcr
        os9 F$SSvc
        bcc OPL_BeginDone
OPL_Undo
        pshs b
        lbsr Close
        puls b
OPL_Unregister
        pshs b
        lbsr TermTimer
        puls b
        orcc #1
OPL_BeginDone
        rts

; F$SSvc entry, system state, U=OS-9 caller frame. Preserve the user
; registers through that frame. B=$80..$8C selects the same SetStat
; code, B=0 reads status, B=$FE claims the worker, B=$FD resets for a
; second worker and B=$FF releases the session. No user pointers
; are passed. OPL_Frame supplies only PD.RGS to the shared SCF routines.
; Return carry/B on error. D/X/Y/U/CC scratch in system state.
OPL_Call
        leax OPL_Data,pcr
        ldy <D.Proc
        lda R$B,u
        cmpa #OPL_Claim
        beq OPL_ClaimChild
        cmpa #OPL_Rearm
        beq OPL_ParentDrop
        cmpa #OPL_Drop
        beq OPL_DropRequest
        cmpy OPL_Process,x
        lbne Busy
        leay OPL_Frame,x
        stu PD.RGS,y
        tfr x,u
        tsta
        beq OPL_Status
        cmpa #$80
        lblo Unknown
        lbra SetStat
OPL_Status
        ifdef OPL_WORKER_WAIT
; The worker has queued EOF when Sealed is set. Give the existing
; helper its normal bounded turn before taking the drain snapshot.
; System process, U=driver. Keep Y=frame across the helper. No extra
; mask around the call. Status returns D/X/Y in the caller's frame
; with carry clear. Build both halves with OPL_WORKER_WAIT.
        tst Sealed,u
        beq OPL_ReadState
        pshs y
        lbsr OPL_AssistDue
        puls y
OPL_ReadState
        else
        lda #$80
        endc
        lbra GetStat

; Y=current process descriptor, X=private state. Only the one child of
; the waiting installer can claim the queue. No OS call or IRQ masking.
OPL_ClaimChild
        ldd OPL_Process,x
        lbne Busy
        ldu OPL_Parent,x
        lda P$PID,y
        lbeq Busy
        cmpa P$ID,u
        lbne Busy
        lda P$ID,y
        cmpa P$CID,u
        lbne Busy
        sty OPL_Process,x
        lbra OK

; On worker death F$Wait returns after OS-9 has discarded its task.
; The parent's DAT never contained the worker's song mappings. Discard
; only their bookkeeping before releasing the underlying owned blocks.
; If the parent exited first, the live worker must clear its own maps.
OPL_DropRequest
        cmpy OPL_Process,x
        bne OPL_ParentDrop
        tst P$PID,y
        lbne OK
        bra OPL_DoDrop
OPL_ParentDrop
        cmpy OPL_Parent,x
        lbne Busy
        tst P$CID,y
        lbne Busy
        leay OwnedMaps,x
        clrd
        ldb #8
OPL_ForgetMap
        sta ,y+
        sta ,y+
        decb
        bne OPL_ForgetMap
        lda R$B,u
        cmpa #OPL_Rearm
        beq OPL_NextWorker
OPL_DoDrop
        stu OPL_Frame+PD.RGS,x
        tfr x,u
        bra OPL_Release

; System process, waiting parent only, X=state, no live child. Reuse
; the registration, never the song or its mappings. Close stops output
; and returns the queue. Open starts empty. Carry/B stops the repeat.
OPL_NextWorker
        tfr x,u
        lbsr Close
        lbcs Return
        clrd
        std OPL_Process,u
        leay OPL_Frame,u
        lbra Open
; System process only. U=private state. No active pointers into the
; resident area may remain when we return its pages. First check both
; dispatch entries, then stop, free blocks and unregister. F$SSvc uses
; a signed relative displacement, so the inverse displacement restores
; the original zero entries. No OS calls or frees are made from IRQ.
OPL_Release
        leax OPL_Call,pcr
        tfr x,d
        ldx <D.UsrDis
        cmpd OPL_Service*2,x
        lbne Busy
        ldx <D.SysDis
        cmpd OPL_Service*2,x
        lbne Busy
        lbsr Close
        lbcs Return
        lbsr TermTimer
        lbcs Return
        OPL_Unpublish
        lbcs Return
; Tail-dispatch F$SRtMem through the system table. Its RTS must return
; directly to OS-9, never to the pages it just freed. Supply D=size,
; U=base in the register frame. The user wrapper saves its original U.
        ldx OPL_Frame+PD.RGS,u
        leay OPL_Code,pcr
        sty R$U,x
        ldd #OPL_Size
        std R$D,x
        tfr x,u
        ldx <D.SysDis
        jmp [F$SRtMem*2,x]

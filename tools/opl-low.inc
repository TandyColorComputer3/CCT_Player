; Enter from OPL_BootStat with both service entries free. Only the
; launcher may install this copy. Its primary module pins the
; same 8 KiB block as the driver even after I$Close. Save the driver's
; physical block and offset here, never accept a user-supplied address.
; System process, D/X/Y/U/W scratch, OPL_BootExit restores Y/U/W.
        ldd #256
        os9 F$SRqMem
        lbcs OPL_BootExit
        leax OPL_Stub,pcr
        tfr u,y
        ldw #OPL_StubEnd-OPL_Stub
        tfm x+,y+
        ldx <D.Proc
        stx StubParent-OPL_Stub,u
        lda P$PModul,x       ; high byte of primary module address
        lsra
        lsra
        lsra
        lsra
        anda #$0e            ; two bytes per 8 KiB process DAT entry
        leax P$DATImg,x
        ldy a,x
        ldx <D.SysDAT
        cmpy 2,x             ; this stock boot links the driver in slot 1
        bne StubInvalid
        sty StubBlock-OPL_Stub,u
        leax OPL_Code,pcr
        cmpx #$2000
        blo StubInvalid
        cmpx #$4000-OPL_Bytes
        bhi StubInvalid
        leax -$2000,x
        stx StubOffset-OPL_Stub,u
        leay ,u
        os9 F$SSvc           ; publish only the one-shot entry
        lbcc OPL_BootExit
        bra StubFree
StubInvalid
        comb
        ldb #E$BMode
StubFree
        pshs cc,b
        ldd #256
        os9 F$SRtMem
        puls cc,b
        lbra OPL_BootExit

; Everything from here through StubEnd runs in one temporary system page.
OPL_Stub
        fcb OPL_Service
        fdb StubCall-*-2
        fcb $80
StubParent fdb 0
StubBlock  fdb 0
StubOffset fdb 0
StubZero   fcb 0

; System process, U=caller's register frame. Consume the temporary entry
; exactly once, before publishing playback at its final address. No IRQ
; is registered here. D/X/Y/U/W scratch. X in the caller frame reports
; setup status, carry/B reports failure to remove or return the stub.
StubCall
        ldx <D.Proc
        ldy StubParent,pcr
        cmpr x,y
        beq StubCheck
; In detach mode the launcher has just forked a waiting copy of itself.
; Only its direct child can take over, and only to start playback. The
; installer is still waiting in F$Sleep. No user-provided PID is trusted.
        lda R$B,u
        cmpa #OPL_Start
        bne StubBusy
        lda P$PID,x
        beq StubBusy
        cmpa P$ID,y
        bne StubBusy
        lda P$ID,x
        cmpa P$CID,y
        bne StubBusy
StubCheck
; Recheck the source in the caller's own DAT before reading a byte.
        lda P$PModul,x
        lsra
        lsra
        lsra
        lsra
        anda #$0e
        leax P$DATImg,x
        ldd a,x
        cmpd StubBlock,pcr
        bne StubBusy
        leax StubCall,pcr
        tfr x,d
        ldx <D.UsrDis
        cmpd OPL_Service*2,x
        bne StubBusy
        ldx <D.SysDis
        cmpd OPL_Service*2,x
        beq StubOwned
StubBusy
        comb
        ldb #E$DevBsy
        rts
StubOwned
        OPL_Unpublish
        bcc StubRemoved
        rts
StubRemoved
        pshs u
        lda R$B,u
        cmpa #OPL_Start
        bne StubDone         ; abort after a failed close
        bsr StubLoad
        bcs StubResult
StubDone
        clrb
StubResult
        puls x
        clra
        std R$X,x
; Tail return through OS-9, just as in OPL_Release. The next instruction
; after freeing this page must be in the kernel.
        leay OPL_Stub,pcr
        sty R$U,x
        ldd #256
        std R$D,x
        tfr x,u
        ldx <D.SysDis
        jmp [F$SRtMem*2,x]

; F$SRqMem searches downward. On this boot at most twelve contiguous
; free pages sit above slot 1. Return that much from the high end of
; our request immediately, leaving playback below the desktop pages.
; System startup only, no interrupt mask. Return carry/B on failure.
StubPages equ (OPL_Size+255)&$ff00
StubSpare equ 12*256
StubLoad
        ldd #StubPages+StubSpare
        os9 F$SRqMem
        bcs StubReturn
        pshs u
        leau StubPages,u
        ldd #StubSpare
        os9 F$SRtMem
        ldu ,s
        bcs StubWhole
; F$LDAXY reads one byte from the pinned block at X via the DAT word
; at Y. OS-9 restores the map after each byte. No playback deadline yet.
        leay StubBlock,pcr
        ldx StubOffset-StubBlock,y
        ldw #OPL_Bytes
StubCopy
        os9 F$LDAXY
        bcs StubFailed
        sta ,u+
        leax 1,x
        decw
        bne StubCopy
        leax StubZero-StubBlock,y
        ldw #MemSize
        tfm x,u+
        ldu ,s
        jsr OPL_Begin-OPL_Code,u
        bcc StubPop
        ldu ,s
; Never release a page with an outstanding callback after failed rollback.
        ifne TimerInstalled-IRQInstalled-1
        error The one-page installer checks both flags together
        endc
        ldx OPL_Bytes+IRQInstalled,u  ; IRQ and VIRQ flags, preserve error B
        bne StubPop
StubFailed
        ldu ,s
        pshs cc,b
        ldd #StubPages
        bra StubRelease
StubWhole
        pshs cc,b
        ldd #StubPages+StubSpare
StubRelease
        os9 F$SRtMem
        puls cc,b
StubPop
        leas 2,s
StubReturn
        rts
OPL_StubEnd
        ifgt OPL_StubEnd-OPL_Stub-256
        error Startup must fit in one page
        endc

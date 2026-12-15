* Research launcher: ownerprobe [w|d|s] [o|p|g] /absolute/file
* w waits, d exits during the track, s asks the child to stop then waits.
* User state throughout. X points to command tail, U to process data.
* Entry never returns. A/B/X/Y/CC scratch. B carries status to F$Exit.
* F$Fork copies the bounded parameter area. Normally the child opens audio.
* OPL_PAGED uses a waiting parent for setup and teardown. Only that test
* accepts k to send S$Kill to its own child instead of a graceful stop.
* The host runner rejects playlists. This probe does not parse file headers.
* No terminal mode changes or audio path inheritance.
H6309   equ 1
        include os9.d
        ifdef OPL_PAGED
        include tools/opl-paged.def
        endc
        mod End,Name,$11,$80,Entry,Size
        org 0
Policy  rmb 1
Child   rmb 1
        ifdef OPL_REPEAT
Again   rmb 1
Length  rmb 2
        endc
Params  rmb 128
        rmb 512
Size    equ .
Name    fcs "ownerprobe"
        fcb 1
        ifdef DEMAND
Opl     fcs "/h1/cctopl"
Psg     fcs "/h1/cctirq"
Gmc     fcs "/h1/cctgmc"
        else
Opl     fcs "cctopl"
Psg     fcs "cctirq"
Gmc     fcs "cctgmc"
        endc
Prefix  fcc "-l 0 "
Entry   lda ,x+
        cmpa #32
        beq Entry
        ifdef OPL_LOW
* Private binary parameter of our forked waiting copy. Never a Shell option.
        cmpa #OPL_Waiter
        beq Mode
        endc
        cmpa #'w'
        beq Mode
        cmpa #'d'
        beq Mode
        ifdef OPL_PAGED
        cmpa #'k'
        beq Mode
        endc
        cmpa #'s'
        bne Bad
Mode    sta Policy,u
        lda ,x+
        cmpa #32
        bne Bad
        lda ,x+
        leay Opl,pcr
        cmpa #'o'
        beq Path
        leay Psg,pcr
        cmpa #'p'
        beq Path
        leay Gmc,pcr
        cmpa #'g'
        bne Bad
Path    lda ,x+
        cmpa #32
        bne Bad
        lda ,x
        cmpa #'/'
        bne Bad
        pshs y
        leay Params,u
        ldd Prefix,pcr
        std ,y++
        ldd Prefix+2,pcr
        std ,y++
        lda #32
        sta ,y+
        ldb #5
Copy    lda ,x+
        sta ,y+
        incb
        cmpa #13
        beq Launch
        cmpa #32
        bls Bad
        cmpb #128
        blo Copy
Bad     ldb #E$BPNam
        os9 F$Exit
* X=worker name, Y=parameter length including CR, U=parameter start.
* F$Fork returns A=child or B=error with carry set. Save U across fork.
        ifdef OPL_PAGED
        include tools/opl-parent.inc
        else
Launch  puls x
        clra
        tfr d,y
        pshs u
        leau Params,u
        ldd #$1100
        os9 F$Fork
        puls u
        bcs Exit
        sta Child,u
        lda Policy,u
        cmpa #'w'
        beq Wait
* Approximate a foreground lifetime without a UI. F$Sleep may wake early.
* A failed sleep or send exits with the OS error. The independent worker
* still owns its audio path and is responsible for its own cleanup.
* Confirm actual overlap from the guest trace, never from the delay alone.
        ifndef HOLD_TICKS
HOLD_TICKS equ 361
        endc
        ldx #HOLD_TICKS
        os9 F$Sleep
        bcs Exit
        lda Policy,u
        cmpa #'s'
        beq Cancel
        clrb
Exit    os9 F$Exit
* F$Send addresses only this unreaped child. F$Wait returns its exit status
* in B or the OS error. The owner handles S$Intrpt through its normal path.
Cancel  lda Child,u
        ldb #S$Intrpt
        os9 F$Send
        bcs Exit
Wait    os9 F$Wait
        bra Exit
        endc
        emod
End     equ *

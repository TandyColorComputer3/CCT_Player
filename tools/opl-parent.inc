* User-state stock-boot experiment. The waiting process starts the
* service so it can release it after a fatal signal to its only child.
* In detach mode the foreground launcher forks a waiting copy of itself.
* No audio or installer path crosses F$Fork. B=length, X from stack,
* U=process data. D/X/Y/CC scratch. All exits go to F$Exit with B=status.
OPL_Device fcc "/oplp"
        fcb 13
        ifdef OPL_LOW
OPL_WaitPrefix fcb 32,OPL_Waiter
        fcc " o "
        else
OPL_WaitPrefix fcc " w o "
        endc
Launch  puls x
        clra
        tfr d,y
        lda Policy,u
        ifdef OPL_LOW
        cmpa #OPL_Waiter
        bne OPL_Setup
        lda #'w'
        sta Policy,u
        pshs x,y
        bra OPL_StartHere
        else
        cmpa #'d'
        bne OPL_Setup
        endc
OPL_Detach
        leax OPL_WaitPrefix,pcr
        ldd ,x
        std Params,u
        ldd 2,x
        std Params+2,u
        leax Name,pcr
        bsr OPL_Fork
        ifdef OPL_LOW
        lbcs OPL_DropSession
        else
        bcs Exit
        endc
        ldx #HOLD_TICKS
        os9 F$Sleep
        bcs Exit
        clrb
Exit    os9 F$Exit

* X=program, Y=length. The child gets a copy of the parameters.
* Return PID in A or carry/B on error. U preserved.
OPL_Fork
        pshs u
        leau Params,u
        ldd #$1100
        os9 F$Fork
        puls u,pc

* User state. I$Open links the SCF installer only until I$Close. Once
* installed, every exit goes through Drop, including a failed F$Fork.
OPL_Setup
        pshs x,y
        leax OPL_Device,pcr
        lda #UPDAT.
        os9 I$Open
OPL_AfterOpen
        bcs Exit
        pshs a
        ldb #OPL_Install
        os9 I$SetStt
        puls a
        ifdef OPL_LOW
        lbcs OPL_InstallError
        else
        bcs OPL_InstallError
        endc
        os9 I$Close
        bcs OPL_DropSession
        ifdef OPL_LOW
* With both widgets running the extra waiting process would cost the
* last two pages needed during I$Open. Fork it only after I$Close.
        lda Policy,u
        cmpa #'d'
        bne OPL_StartHere
        puls x,y
        bra OPL_Detach
OPL_StartHere
* The single-use startup call runs only after IOMan unmaps the driver.
* Save U across the kernel page return. X holds the setup error or zero.
* A failed close skips startup and requests release of the stub instead.
        pshs u
        ldb #OPL_Start
        os9 OPL_Service
        puls u
        bcs Exit
        tfr x,d
        tstb
        bne Exit
        endc
        puls x,y
        ifdef OPL_REPEAT
        sty Length,u
        clr Again,u
OPL_RunChild
        endc
        bsr OPL_Fork
        bcs OPL_DropSession
        sta Child,u
        lda Policy,u
        cmpa #'w'
        beq Wait
        ldx #HOLD_TICKS
        os9 F$Sleep
        bcs Wait
        ldb #S$Intrpt
        lda Policy,u
        cmpa #'k'
        bne Cancel
        ldb #S$Kill
Cancel  lda Child,u
        os9 F$Send
* Wait even on a failed send. The child may have finished meanwhile.
Wait    os9 F$Wait
        bcs OPL_DropSession
        cmpa Child,u         ; a wake signal alone does not reap the child
        bne Wait
        ifdef OPL_REPEAT
* Test exactly one additional worker on normal completion. B is the
* child's exit status. Never repeat a cancellation or failed launch.
        tstb
        bne OPL_DropSession
        lda Policy,u
        cmpa #'w'
        bne OPL_DropSession
        tst Again,u
        bne OPL_DropSession
        inc Again,u
        ldb #OPL_Rearm
        os9 OPL_Service
        bcs OPL_DropSession
        leax Opl,pcr
        ldy Length,u
        bra OPL_RunChild
        endc
OPL_DropSession
        pshs b,u
        ldb #OPL_Drop
        os9 OPL_Service
        lbcs Exit
        puls b,u
        lbra Exit
OPL_InstallError
        pshs b
        os9 I$Close
        puls b
        lbra Exit

*******************************************************************************
* Return to Shell while the last track is still playing
*
* Shell waits for its direct child. For an interactive command that
* child installs sound once, then forks this same reentrant module.
* The forked copy owns all music files, the queue and the display.
* Q S and normal completion let the launcher collect it. Q F ends
* only the launcher. OS-9 clears the worker's parent ID on that exit.
*******************************************************************************
CCT_NotAdopted equ $7F          ; private child status before transfer
CCT_WorkerTag equ $FF43
CCT_Detach equ $81
CCT_Self fcc "cctplay"
      fcb C$CR
; User state, U = data. Does not return. D/X/Y/CC scratch.
; Reuse the empty 540-byte frame for the private prefix and at most
; 255 bytes including CR. F$Fork copies Y bytes from U. X names our
; own module. A returns the child ID. On failure B holds the error
; and the launcher still owns all cleanup. No file or chip open yet.
CCT_Launch
      clr <uiQuiet
      ldx <cmdlinePtr
      leay uiFrame,U
      ldd #CCT_WorkerTag
      std ,Y++
      ldb #255
LaunchCopy
      lda ,X+
      sta ,Y+
      cmpa #C$CR
      beq LaunchReady
      decb
      bne LaunchCopy
      ldb #E$BPNam
      lbra CCT_OPEN_ERROR
LaunchReady
      pshs U
      leau uiFrame,U
      pshs U
      tfr Y,D
      subd ,S++
      tfr D,Y
      leax CCT_Self,PCR
      ldd #$1100
      os9 F$Fork
      puls U
      lbcs CCT_OPEN_ERROR
      sta <uiChild
; Wait without polling. A zero PID means a signal interrupted
; F$Wait. Forward cancellation only to our unreaped child. The
; worker performs the usual stop and cleanup before we return B.
LaunchWait
      tst <abortFlag
      beq LaunchSleep
      clr <abortFlag
      lda <uiChild
      ldb #S$Intrpt
      os9 F$Send
LaunchSleep
      os9 F$Wait
      bcs LaunchExit
      tsta
      beq LaunchWait
LaunchExit
      cmpb #CCT_NotAdopted
      lbeq CCT_OPEN_ERROR
      os9 F$Exit
LaunchFailed
      ldb #CCT_NotAdopted
      os9 F$Exit

; User state, after CCT_PanelEnd restored the cursor. D/X/Y/CC
; scratch, U preserved. Close only our inherited standard paths.
; No more keyboard reads or completion message. Music paths and
; mappings still belong to this process. Reuse the idle frame for
; the 512-byte Level II descriptor. Never send to PID zero (broadcast).
; If the parent has gone or notification fails, finish normally.
CCT_DetachShell
      inc <uiQuiet
      lda #2
DropConsole
      pshs A
      os9 I$Close
      puls A
      deca
      bpl DropConsole
      os9 F$ID
      bcs DetachDone
      leax uiFrame,U
      os9 F$GPrDsc
      bcs DetachDone
      lda uiFrame+P$PID,U
      beq DetachDone
      ldb #CCT_Detach
      os9 F$Send
DetachDone
      rts

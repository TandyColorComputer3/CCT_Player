* Disposable MAME test only. Run in a fresh full CoWin text window.
* CWArea changes the working rectangle, never the display mode.
* Restore the full size before reporting on standard error.
H6309 equ 1
      include os9.d
      mod End,Name,Prgrm+Objct,ReEnt,Start,DataSize
      org 0
Area  rmb 4
Width rmb 1
Rows  rmb 1
Full  rmb 2
Result rmb 1
Digits rmb 7
DataSize equ .+256
Name  fcs "winsize"
      fcb 1
      include cct-window.inc

; U = process data. D/X/Y and flags scratch. Check every width
; at every height. No music or key input. Exit with E$BMode on
; a mismatch. Unsupported stdout is an expected skip.
Start clr Result,U
      lbsr CCT_Window
      lbcs Skip
      leax 1,X
      tfr X,D
      stb Full,U
      tfr Y,D
      stb Full+1,U
      ldd #$1B25
      std Area,U
      clra
      clrb
      std Area+2,U
      ldd #$0101
      std Width,U
Next  lbsr SetArea
      bcs Fail
      lbsr CCT_Window
      bcc Measure
      lda Width,U
      cmpa #1
      bne Fail
      bra More
Measure
      leax 1,X
      tfr X,D
      cmpb Width,U
      bne Fail
      tfr Y,D
      cmpb Rows,U
      bne Fail
More  lda Width,U
      cmpa Full,U
      beq Taller
      inc Width,U
      bra Next
Taller
      lda Rows,U
      cmpa Full+1,U
      beq Passed
      lda #1
      sta Width,U
      inc Rows,U
      bra Next
Passed
      leax Digits,U
      lda Full,U
      bsr Decimal
      lda #'x
      sta ,X+
      lda Full+1,U
      bsr Decimal
      ldd #$0D0A
      std ,X
      leax Digits,U
      ldy #7
      lda #2
      os9 I$Write
      bcs Exit
      leax Good,PCR
      ldy #GoodEnd-Good
      bra Report
Skip  leax Off,PCR
      ldy #OffEnd-Off
      bra Report
Fail  ldb #E$BMode
      stb Result,U
      ldd Full,U
      std Width,U
      bsr SetArea
      leax Bad,PCR
      ldy #BadEnd-Bad
Report
      lda #2
      os9 I$Write
      bcs Exit
      ldb Result,U
Exit  os9 F$Exit
; Send one complete CoWin command. Carry/B report any write error.
SetArea
      leax Area,U
      ldy #6
      lda #1
      os9 I$Write
      rts
; A = text dimension (1..80). Append two digits to X. D scratch.
Decimal
      ldb #'0
Tens  cmpa #10
      blo Ones
      suba #10
      incb
      bra Tens
Ones  adda #'0
      stb ,X+
      sta ,X+
      rts
Good  fcc "Window sizes PASS"
      fcb 13,10
GoodEnd equ *
Bad   fcc "Window sizes FAIL"
      fcb 13,10
BadEnd equ *
Off   fcc "Display skipped"
      fcb 13,10
OffEnd equ *
      emod
End   equ *

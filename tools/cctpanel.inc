*******************************************************************************
* The compact player runs in user state
*
* Install returns 2 only for the waiting parent. Require a keyboard
* and a sized output path too. Background launches keep Todd's normal
* output and never poll the keyboard. D/X/Y and flags scratch, U data.
*******************************************************************************
CCT_Interactive
      lda <uiActive
      clr <uiActive
      cmpa #2
      bne PanelOff
      leax uiOptions,U
      ldd #SS.Opt
      os9 I$GetStt
      bcs PanelOff
      lda PD.DTP-PD.OPT,X
      cmpa #DT.SCF
      bne PanelOff
      ldd #SS.KySns
      os9 I$GetStt
      bcs PanelOff
      lbsr CCT_Window
      bcs PanelOff
      inc <uiActive
      inc <uiQuiet
PanelOff
      rts

; Begin one song. Prefer the format's title to the leaf of its path.
; Keep the playlist cursor on the current item until natural completion.
; U = player data, D/X/Y and flags scratch. No keyboard or disk I/O.
CCT_PanelStart
      clra
      clrb
      std <uiLastTick
      std <uiFraction
      std <uiSecond
      std <uiNext
      std <uiArtist
      sta <uiMode
      sta <uiRows
      sta <uiAuto
      sta <uiProblem
      lda vgmSongLengthMins,U
      ldb #60
      mul
      addb vgmSongLengthSecs,U
      adca #0
      std <uiTotal
      tst vgmLoopCount,U
      bpl PanelPath
      clr <uiTotal
      clr <uiTotal+1
PanelPath
      lbsr CCT_Folder
      tst <uiCCT
      beq PanelTag
      leax strCCTtitleName,U
      leay strCCTauthorName,U
      bra PanelTitle
PanelTag
      tst gd3TagFlag,U
      beq PanelNext
      leax gd3TagTrackName,U
      leay gd3TagAuthorName,U
PanelTitle
      tst ,X
      beq PanelNext
      stx <uiTitle
      sty <uiArtist
PanelNext
      tst <playlistFlag
      beq PanelStartDone
      ldx <playlistPtr
      ldb #255
PanelFind
      lda ,X+
      cmpa #13
      beq PanelFound
      decb
      bne PanelFind
      bra PanelStartDone
PanelFound
      tst ,X
      beq PanelStartDone
      stx <uiNext
      inc <uiAuto
PanelStartDone
      inc <uiDirty
      rts

; Entry A = minimum ready blocks, zero during a full-queue sleep or
; the final drain. After publishing, defer display and directory work
; if the decoder is falling behind. Never wait for a key.
; Status returns X = count:state, Y = score tick from the driver. Decoding
; can run minutes ahead, so songTick is unsuitable for the display.
; Accumulate unsigned differences across 16-bit wraps. At NTSC rates
; 60 ticks approximate one second. Repaint only on seconds or changes.
; U preserved, D/X/Y and flags scratch. Sound errors remain the
; responsibility of CCT_BORROW and CCT_DRAIN.
CCT_Panel
      tst <abortFlag
      bne PanelReturn
      pshs A
      ldb #CCT_Status
      os9 CCT_Service
      tfr X,D                  ; A = queued blocks, B = state
      bcc PanelReady
      leas 1,S
      rts
PanelReady
      cmpa ,S+
      blo PanelReturn
      cmpb #CCT_Running
      bne PanelReturn
      cmpy #$FFFF
      beq PanelInput
      tfr Y,D
      subd <uiLastTick
      sty <uiLastTick
      addd <uiFraction
PanelSeconds
      cmpd #60
      blo PanelRemainder
      subd #60
      ldx <uiSecond
      leax 1,X
      stx <uiSecond
      inc <uiDirty
      bra PanelSeconds
PanelRemainder
      std <uiFraction
PanelInput
      bsr CCT_ReadKey
      tst <abortFlag
      bne PanelReturn
      lda <uiMode
      cmpa #1
      bne PanelPaint
      lbsr CCT_Scan
PanelPaint
      tst <uiDirty
      lbne CCT_Draw
PanelReturn
      rts

; One SCF byte when ready. The raw read echoes on a normal Shell
; path. Save the path options, suppress echo just for that read and
; restore it even on a read error. Never hold settings over a sleep.
; U data retained. D/X/Y and flags scratch. Ignore absent input.
CCT_ReadKey
      ldd #SS.Ready
      os9 I$GetStt
      bcs PanelReturn
      leax uiOptions,U
      ldd #SS.Opt
      os9 I$GetStt
      bcs PanelReturn
      lda PD.EKO-PD.OPT,X
      pshs A
      clr PD.EKO-PD.OPT,X
      clra
      os9 I$SetStt
      puls A
      bcs PanelReturn
      sta PD.EKO-PD.OPT,X
      leax uiKey,U
      ldy #1
      clra
      os9 I$Read
      pshs CC
      leax uiOptions,U
      ldd #SS.Opt
      os9 I$SetStt
      puls CC
      bcs PanelReturn
      lda <uiKey
      lbsr CONVERT_UPPERCASE
      inc <uiDirty
      ldb <uiMode
      cmpb #2
      beq PanelAnswer
      cmpa #'Q
      beq PanelAsk
      cmpa #'B
      beq PanelToggle
      tstb
      lbne CCT_BrowseKey
      rts
PanelToggle
      tstb
      lbeq CCT_Browse
PanelBack
      lbsr CCT_CloseDir
      clr <uiMode
      rts
PanelAsk
      lbsr CCT_CloseDir
      lda #2
      sta <uiMode
      rts
PanelAnswer
      cmpa #'S
      beq PanelStop
      cmpa #'F
      bne PanelBack
; Finish this track only. Keep the owner alive for refills and
; teardown. No more console reads or M3U advances. End endless loops
; at the next source loop boundary, preserving already queued data.
      inc <uiFinish
      clr vgmLoopCount,U
      lbsr CCT_PanelEnd
      clr <uiActive
      leax FinishLine,PCR
      lbra PRINT_STR_OS9
PanelStop
      lda #$FF
      sta <abortFlag
      rts

; Erase only the rows we painted. Release the browser path on
; natural completion, stop, signal and track selection. U preserved.
CCT_PanelEnd
      lbsr CCT_CloseDir
      tst <uiRows
      beq PanelEnded
      lda #3
      sta <uiMode
      bsr CCT_Draw
      clr <uiRows
PanelEnded
      rts

*******************************************************************************
* Paint relative to the previous frame, never clear the whole window.
* Each line starts at column zero and reserves the last cell. $09
* moves up, $03 erases this line. Blank excess lines when collapsing.
* One I$Write owns the complete frame. No screen memory or GShell
* window handles belong to cctplay. U preserved, D/X/Y/CC scratch.
*******************************************************************************
CCT_Draw
      clr <uiDirty
      lbsr CCT_Window
      lbcs DrawExit
      cmpx #79
      bls DrawWidth
      ldx #79
DrawWidth
      tfr X,D
      stb <uiWidth
      tfr Y,D
      stb <uiHeight
      cmpb <uiRows
      bhs DrawReady
      clr <uiRows
DrawReady
      leay uiFrame,U
      ldb <uiRows
      beq DrawTop
      decb
      beq DrawTop
DrawUp
      lda #9
      sta ,Y+
      decb
      bne DrawUp
DrawTop
      clr <uiLine
      lbsr CCT_Line
      lda <uiMode
      beq DrawPlayer
      cmpa #3
      beq DrawSend
      cmpa #1
      bne DrawQuit
      lbsr CCT_DrawList
      bra DrawSend
DrawQuit
      leax AskLong,PCR
      lda <uiWidth
      cmpa #29
      bhs DrawPrompt
      leax AskShort,PCR
DrawPrompt
      lbsr CCT_Text
      bra DrawSend
DrawPlayer
      lbsr CCT_Now
DrawSend
      lda <uiLine
      ldb <uiRows
      sta <uiRows
      subb <uiRows
      bls DrawWrite
      pshs B
DrawBlank
      lda #10
      sta ,Y+
      ldx #$0D03
      stx ,Y++
      decb
      bne DrawBlank
      puls B
DrawReturn
      lda #9
      sta ,Y+
      decb
      bne DrawReturn
DrawWrite
      leax uiFrame,U
      pshs X
      tfr Y,D
      subd ,S++
      tfr D,Y
      lda #STDOUT
      os9 I$Write
DrawExit
      rts

; Y advances through the frame. X points to a terminated string.
; Only printable ASCII reaches CoWin. uiCols limits every field.
CCT_Line
      tst <uiLine
      beq LineFirst
      lda #10
      sta ,Y+
LineFirst
      ldd #$0D03
      std ,Y++
      inc <uiLine
      lda <uiWidth
      sta <uiCols
      rts
CCT_Text
      lda ,X+
      cmpa #32
      blo TextDone
      cmpa #127
      blo TextChar
      lda #'?
TextChar
      bsr CCT_Char
      tst <uiCols
      bne CCT_Text
TextDone
      rts
CCT_Space
      lda #32
CCT_Char
      tst <uiCols
      beq TextDone
      dec <uiCols
      sta ,Y+
      rts

; Render a duration in D as MM:SS. Saturate unusually long display
; values at 99:59, without changing the queue or loop deadlines.
CCT_Time
      cmpd #5999
      bls TimeStart
      ldd #5999
TimeStart
      ldx #0
TimeMinute
      cmpd #60
      blo TimeSeconds
      subd #60
      leax 1,X
      bra TimeMinute
TimeSeconds
      pshs B
      tfr X,D
      bsr CCT_Pair
      lda #':
      bsr CCT_Char
      puls B
CCT_Pair
      lda #'0
PairTen
      cmpb #10
      blo PairOnes
      subb #10
      inca
      bra PairTen
PairOnes
      bsr CCT_Char
      tfr B,A
      adda #'0
      bra CCT_Char

; A bar cell represents total / width seconds. Repeated addition
; retains fractions without a multiply overflow. D/X scratch.
CCT_Bar
      ldd <uiTotal
      beq BarExit
      clr <uiBarRest
      clr <uiBarRest+1
      clr <uiUsed
      ldb <uiBar
      beq BarExit
BarCell
      pshs B
      ldd <uiSecond
      cmpd <uiTotal
      blo BarPart
      ldd <uiTotal
BarPart
      addd <uiBarRest
      cmpd <uiTotal
      blo BarDash
      subd <uiTotal
      inc <uiUsed
BarDash
      std <uiBarRest
      puls B
      decb
      bne BarCell
      ldb <uiBar
BarPrint
      lda #45
      tst <uiUsed
      beq BarSend
      dec <uiUsed
      lda #61
BarSend
      lbsr CCT_Char
      decb
      bne BarPrint
BarExit
      rts

; Use three or four rows when possible. Keep a one-row fallback.
; Y advances through the frame. All choices use working dimensions.
CCT_Now
      lda <uiHeight
      cmpa #3
      lblo NowSmall
      lda <uiWidth
      cmpa #21
      lblo NowSmall
      suba #7
      sta <uiCols
      ldx <uiTitle
      lbsr CCT_Text
      ldx <uiArtist
      beq NowHint
      tst ,X
      beq NowHint
      lda <uiCols
      cmpa #8
      blo NowHint
      lbsr CCT_Space
      lda #'/
      lbsr CCT_Char
      lbsr CCT_Space
      lbsr CCT_Text
NowHint
      lda <uiCols
      adda #7
      sta <uiCols
      cmpa #23
      blo NowBrowse
      lbsr CCT_Space
      leax Opl3Name,PCR
      lda <vgmChipType
      cmpa #1
      beq NowChip
      leax Opl2Name,PCR
      cmpa #2
      beq NowChip
      leax PsgName,PCR
      cmpa #'G
      bne NowChip
      leax GmcName,PCR
NowChip
      lbsr CCT_Text
NowBrowse
      leax KeyHint,PCR
      lda <uiCols
      cmpa #16
      bhs NowKeys
      leax TinyHint,PCR
NowKeys
      lbsr CCT_Text
      lbsr CCT_Line
      lda <uiWidth
      suba #12
      sta <uiBar
      lbsr CCT_Bar
      ldd <uiTotal
      bne NowElapsed
      leax Elapsed,PCR
      lbsr CCT_Text
NowElapsed
      lbsr CCT_Space
      ldd <uiSecond
      lbsr CCT_Time
      ldd <uiTotal
      beq NowInfo
      lda #'/
      lbsr CCT_Char
      ldd <uiTotal
      lbsr CCT_Time
NowInfo
      lbsr CCT_Line
      lda <uiWidth
      suba #15
      sta <uiCols
      cmpa #12
      blo NowFolder
      leax FolderLabel,PCR
      lbsr CCT_Text
NowFolder
      leax uiFolder,U
      lbsr CCT_Text
      lda <uiCols
      adda #15
      sta <uiCols
      lbsr CCT_Auto
      lda <uiCols
      cmpa #17
      bhs NowNext
      lda <uiHeight
      cmpa #4
      blo NowDone
      lbsr CCT_Line
NowNext
      leax NextLabel,PCR
      lbsr CCT_Text
      ldx <uiNext
      bne NowName
      leax NoTrack,PCR
NowName
      lbra CCT_Text
NowDone
      rts
CCT_Auto
      leax AutoOff,PCR
      tst <uiAuto
      beq AutoText
      leax AutoOn,PCR
AutoText
      lbra CCT_Text
NowSmall
      lda <uiWidth
      cmpa #10
      blo NowClock
      lsra
      sta <uiCols
      ldx <uiTitle
      lbsr CCT_Text
      lda <uiWidth
      lsra
      adca <uiCols
      sta <uiCols
      lbsr CCT_Space
      lda <uiCols
      suba #6
      bls NowClock
      sta <uiBar
      lbsr CCT_Bar
      lbsr CCT_Space
NowClock
      ldd <uiSecond
      lbra CCT_Time

FinishLine  fcn "Finishing track...\r\n"
AskLong     fcn "S Stop  F Finish  Esc Back"
AskShort    fcn "S Stop F Finish"
Opl3Name    fcn "OPL3"
Opl2Name    fcn "OPL2"
PsgName     fcn "PSG"
GmcName     fcn "GMC"
KeyHint     fcn " B Browse Q Quit"
TinyHint    fcn " B/Q"
Elapsed     fcn "Elapsed"
FolderLabel fcn "Folder: "
NextLabel   fcn " Next: "
NoTrack     fcn "-"
AutoOff     fcn " Auto Play: Off"
AutoOn      fcn " Auto Play: On"

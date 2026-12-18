*******************************************************************************
* Browse without changing either working directory
*
* uiFolder is the current song's folder. uiLocation is the browser's
* independent path. Both end in CR for I$Open. No I$ChgDir, Shell,
* extra process or new window. uiPlaying survives a change of track.
* All these routines run in the player, with U = data. D/X/Y and
* flags are scratch unless specified. No directory access from IRQ.
*******************************************************************************
CCT_Folder
      ldx <filenamePtr
      stx <uiTitle
      leay uiFolder,U
      ldb #128
      clr <uiPathLen
FolderCopy
      lda ,X+
      cmpa #32
      bls FolderEnd
      sta ,Y+
      cmpa #'/
      bne FolderMore
      stx <uiTitle
      stb <uiPathLen
FolderMore
      decb
      bne FolderCopy
FolderEnd
      leay uiFolder,U
      ldb <uiPathLen
      beq FolderHere
      lda #128
      suba <uiPathLen
      leay A,Y
      bra FolderCR
FolderHere
      lda #'.
      sta ,Y+
FolderCR
      lda #13
      sta ,Y
      rts

; X and Y point to two 129-byte local path buffers. Advance both
; through CR. Only paths already bounded by Folder or Join arrive here.
CCT_PathCopy
      lda ,X+
      sta ,Y+
      cmpa #13
      bne CCT_PathCopy
      rts

CCT_Browse
      lda #1
      sta <uiMode
      leax uiFolder,U
      leay uiLocation,U
      bsr CCT_PathCopy
      clr uiRemember,U
      lbra CCT_OpenDir

; Up/down move within the cached rows. Enter on a directory and
; right arrow open it. Left goes up. Moving the cursor never queues
; a song. Esc and B close only the browser. Q is handled by Panel.
CCT_BrowseKey
      cmpa #27
      lbeq PanelBack
      cmpa #8
      lbeq CCT_Parent
      tst <uiCount
      beq BrowseDone
      cmpa #12
      beq BrowseUp
      cmpa #10
      beq BrowseDown
      cmpa #9
      beq BrowseRight
      cmpa #13
      bne BrowseDone
BrowseRight
      pshs A
      ldb <uiChoice
      lbsr CCT_Name
      puls A
      ldb ,X
      cmpb #2
      lbeq CCT_Parent
      tstb
      bne BrowseFolder
      cmpa #13
      bne BrowseDone
      lbra CCT_Select
BrowseFolder
      lbsr CCT_Join
      lbcs BrowseProblem
      leax uiCandidate,U
      leay uiLocation,U
      lbsr CCT_PathCopy
      clr uiRemember,U
      lbra CCT_OpenDir
BrowseUp
      tst <uiChoice
      beq BrowseDone
      dec <uiChoice
      rts
BrowseDown
      lda <uiChoice
      inca
      cmpa <uiCount
      bhs BrowseDone
      sta <uiChoice
BrowseDone
      rts

; Trim one component, remembering it so the parent listing can
; select the directory we just left. Stop at an absolute device
; name. Relative paths may climb with OS-9's ".." notation.
CCT_Parent
      leax uiLocation,U
      leay ,X
ParentFind
      lda ,X+
      cmpa #13
      beq ParentFound
      cmpa #'/
      bne ParentFind
      leay ,X
      bra ParentFind
ParentFound
      leax uiLocation,U
      pshs X
      cmpy ,S++
      beq ParentRelative
      leax -1,Y
      leay uiLocation,U
      pshs Y
      cmpx ,S++
      beq BrowseDone
      bra ParentTrim
ParentRelative
      lda ,X
      cmpa #'.
      bne ParentTrim
      lda 1,X
      cmpa #13
      beq ParentDots
      cmpa #'.
      bne ParentTrim
ParentDots
      leax 1,X
ParentDotLoop
      lda ,X+
      cmpa #13
      bne ParentDotLoop
      leay uiLocation+128,U
      pshs Y
      cmpx ,S++
      bhi BrowseProblem
      lda #'.
      sta -1,X
      lda #13
      sta ,X
      clr uiRemember,U
      bra CCT_OpenDir
ParentTrim
      pshs X
      lda ,X
      cmpa #'/
      bne ParentSave
      leax 1,X
ParentSave
      leay uiRemember,U
      ldb #29
ParentByte
      lda ,X+
      cmpa #13
      beq ParentSaved
      sta ,Y+
      decb
      bne ParentByte
ParentSaved
      clr ,Y
      puls X
      leay uiLocation,U
      pshs Y
      cmpx ,S++
      bne ParentSet
      lda #'.
      sta ,X+
ParentSet
      lda #13
      sta ,X

; One path belongs to the browser. -1 = closed. Reopening, leaving,
; stopping and natural completion all use the same close operation.
CCT_OpenDir
      bsr CCT_CloseDir
      clr <uiChoice
      clr <uiCount
      clr <uiProblem
      clr <uiLimit
      leax uiLocation,U
      lda #DIR.+READ.
      os9 I$Open
      bcs BrowseProblem
      sta <uiDir
      rts
BrowseProblem
      lda #1
      sta <uiProblem
      rts
CCT_CloseDir
      lda <uiDir
      bmi DirClosed
      os9 I$Close
      lda #$FF
      sta <uiDir
DirClosed
      rts

; B = index (0..95). X returns the 32-byte cache record. Byte zero
; is 0 for file, 1 for directory, 2 for parent. Name follows in ASCII.
CCT_Name
      lda #32
      mul
      leax uiNames,U
      leax D,X
      rts

; At most one RBF record per queue pause. SS.FDInf asks RBF for
; one attribute byte using the directory entry's 24-bit sector.
; File names end with bit 7 set, never send that bit to CoWin.
; A missing entry, full cache or read error cannot abort playback.
CCT_Scan
      lda <uiDir
      bmi DirClosed
      leax uiEntry,U
      ldy #DIR.SZ
      os9 I$Read
      lbcs ScanEnd
      cmpy #DIR.SZ
      lbne ScanBad
      lda ,X
      beq DirClosed
      cmpa #$AE
      beq DirClosed
      lda DIR.FD,X
      ldb #1
      tfr D,Y
      lda <uiDir
      ldb #SS.FDInf
      pshs U
      leax uiAttr,U
      ldu uiEntry+DIR.FD+1,U
      os9 I$GetStt
      puls U
      lbcs ScanBad
      ldb <uiCount
      bsr CCT_Name
      tfr X,Y
      clr ,Y
      tst uiAttr,U
      bpl ScanName
      inc ,Y
ScanName
      leax uiEntry,U
      ldd ,X
      cmpd #$2EAE             ; ".." with the RBF end bit
      bne ScanCopy
      lda #2
      sta ,Y
ScanCopy
      leay 1,Y
      pshs Y
      ldb #29
ScanByte
      lda ,X+
      anda #$7F
      sta ,Y+
      tst -1,X
      bmi ScanSaved
      decb
      bne ScanByte
ScanSaved
      clr ,Y
      puls X
      leay uiRemember,U
ScanMatch
      lda ,X+
      cmpa ,Y+
      bne ScanAdd
      tsta
      bne ScanMatch
      lda <uiCount
      sta <uiChoice
ScanAdd
      inc <uiCount
      lda <uiCount
      cmpa #96
      bhs ScanLimit
      cmpa #5
      bhs DirQuiet
      inc <uiDirty
DirQuiet
      rts
ScanLimit
      inc <uiLimit
      bra ScanClose
ScanEnd
      cmpb #E$EOF
      beq ScanClose
ScanBad
      lbsr BrowseProblem
ScanClose
      inc <uiDirty
      lbra CCT_CloseDir

; X = record. Join the browser path and leaf in uiCandidate.
; Reject overlong paths instead of opening a different, truncated one.
; Return carry set on overflow. D/X/Y scratch, U preserved.
CCT_Join
      pshs X
      leax uiLocation,U
      leay uiCandidate,U
      lbsr CCT_PathCopy
      lda #'/
      sta -1,Y
      puls X
      leax 1,X
      pshs X
      leax uiCandidate+128,U
      tfr X,D
      puls X
      pshs D
JoinMore
      lda ,X+
      beq JoinEnd
      cmpy ,S
      bhs JoinLong
      sta ,Y+
      bra JoinMore
JoinEnd
      lda #13
      sta ,Y
      andcc #$FE
      leas 2,S
      rts
JoinLong
      orcc #1
      leas 2,S
      rts

; Enter is the only operation that requests a song change. Check
; that the file opens and has a plausible header before muting.
; Keep this probe path separate from the loader and close it here.
CCT_Select
      bsr CCT_Join
      lbcs BrowseProblem
      leax uiCandidate,U
      lda #READ.
      os9 I$Open
      lbcs BrowseProblem
      pshs A
      leax vgmDataBuffer,U
      ldy #36
      os9 I$Read
      puls A
      pshs CC,Y
      os9 I$Close
      puls CC,Y
      lbcs BrowseProblem
      cmpy #36
      lblo BrowseProblem
      leax vgmDataBuffer,U
      ldd ,X
      cmpd #$5667
      bne SelectCCT
      ldd 2,X
      cmpd #$6D20
      beq SelectGood
SelectCCT
      lda 34,X
      beq SelectBad
      cmpa #3
      bhi SelectBad
      lda 30,X
      beq SelectBad
SelectGood
      leax uiCandidate,U
      leay uiPlaying,U
      lbsr CCT_PathCopy
      inc <uiChange
      lda #$FF
      sta <abortFlag
      rts
SelectBad
      lbra BrowseProblem

; The old track has stopped, its mappings and blocks are gone.
; Reuse Todd's loader and the same service owner. A simultaneous
; BREAK or device error wins over the pending change.
CCT_Switch
      clr <uiChange
      lda <abortFlag
      cmpa #$FF
      lbne EXIT_CLOSE_ALL_PATHS
      tst <soundError
      lbne EXIT_CLOSE_ALL_PATHS
      clr <abortFlag
      clr <playlistFlag
      clr <playlistCurTrack
      inc <uiQuiet
      leax uiPlaying,U
      lbra VGM_OPEN_FILE

; Y advances in the same frame as the player. No disk operations.
; Reserve a heading and a footer, then scroll the cached names under
; the cursor. In tiny windows show just the selected entry.
CCT_DrawList
      lda <uiChoice
      sta <uiScan
      lda <uiWidth
      cmpa #26
      lblo ListSingle
      lda <uiHeight
      cmpa #3
      lblo ListSingle
      cmpa #6
      bls ListSize
      lda #6
ListSize
      sta <uiDepth
      cmpa #3
      beq ListWidths
      tst <uiScan
      beq ListWidths
      dec <uiScan
ListWidths
      lda <uiWidth
      suba #5
      lsra
      sta <uiLeft
ListRow
      lda <uiLeft
      sta <uiCols
      lda <uiLine
      cmpa #1
      bne ListDetail
      ldx <uiTitle
      lbsr CCT_Text
      bra ListPad
ListDetail
      cmpa <uiDepth
      bne ListClock
      leax ListBack,PCR
      lbsr CCT_Text
      bra ListPad
ListClock
      cmpa #2
      bne ListBar
      ldd <uiSecond
      lbsr CCT_Time
      ldd <uiTotal
      beq ListPad
      lda #'/
      lbsr CCT_Char
      ldd <uiTotal
      lbsr CCT_Time
      bra ListPad
ListBar
      cmpa #3
      bne ListInfo
      lda <uiLeft
      sta <uiBar
      lbsr CCT_Bar
      bra ListPad
ListInfo
      cmpa #4
      bne ListNext
      leax uiFolder,U
      lbsr CCT_Text
      bra ListPad
ListNext
      leax AutoTinyOff,PCR
      tst <uiAuto
      beq ListAuto
      leax AutoTinyOn,PCR
ListAuto
      lbsr CCT_Text
ListPad
      tst <uiCols
      beq ListDivider
      lbsr CCT_Space
      bra ListPad
ListDivider
      lda <uiWidth
      suba <uiLeft
      sta <uiCols
      leax Divider,PCR
      lbsr CCT_Text
      lda <uiLine
      cmpa <uiDepth
      beq ListHelp
      cmpa #1
      bne ListFile
      leax uiLocation,U
      lbsr CCT_Text
      bra ListMore
ListFile
      bsr ListEntry
      inc <uiScan
ListMore
      lbsr CCT_Line
      lbra ListRow
ListHelp
      leax ListShort,PCR
      lda <uiCols
      cmpa #24
      blo ListCheck
      leax ListKeys,PCR
ListCheck
      tst <uiLimit
      beq ListSingle
      leax ListFull,PCR
ListSingle
      tst <uiProblem
      bne ListFailed
      lda <uiWidth
      cmpa #26
      blo ListEntry
      lda <uiHeight
      cmpa #3
      bhs ListText
ListEntry
      ldb <uiScan
      cmpb <uiCount
      blo ListMark
      tstb
      bne ListDone
      leax ListEmpty,PCR
      bra ListText
ListMark
      lda #32
      cmpb <uiChoice
      bne ListName
      lda #'>
ListName
      lbsr CCT_Char
      lbsr CCT_Name
      tst ,X+
      beq ListText
      lda #'[
      lbsr CCT_Char
      lbsr CCT_Text
      lda #']
      lbra CCT_Char
ListFailed
      leax ListError,PCR
ListText
      lbra CCT_Text
ListDone
      rts
AutoTinyOn  fcn "Auto: On"
AutoTinyOff fcn "Auto: Off"
Divider     fcn " | "
ListBack    fcn "B Back"
ListShort   fcn "Enter Select"
ListKeys    fcn "Enter Open/Play  Left Up"
ListError   fcn "Cannot open"
ListFull    fcn "First 96"
ListEmpty   fcn "(empty)"

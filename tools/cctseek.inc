*******************************************************************************
* Tap to change songs, hold to move inside the current song
*
* Only the main foreground player comes here. A = Left (8) or
* Right (9). Save the first OS-9 clock sample, ignoring SCF auto-repeat.
* User state. U = data. D/X/Y/flags scratch throughout the panel.
* VTIO supplies the held bits in A via SS.KySns. No PIA scans or
* blocking wait for release. D.Tick wraps each second.
*******************************************************************************
CCT_Arrow
      tst <uiIdle
      bne ArrowReturn
      tst <uiArrow
      bne ArrowReturn
      sta <uiArrow
      lda <uiClock
      sta <uiMark
ArrowReturn
      rts
CCT_Held
      tst <abortFlag
      bne ArrowReturn
      ldd #SS.KySns
      os9 I$GetStt
      bcs ArrowRelease
      ldb <uiArrow
      cmpb #8
      bne HeldRight
      bita #$20
      bra HeldCheck
HeldRight
      bita #$40
HeldCheck
      beq ArrowRelease
      lda <uiMark
      suba <uiClock
      bcc HeldElapsed
      adda #60
HeldElapsed
      cmpa #18                 ; 0.3 seconds at nominal 60 Hz
      blo ArrowReturn
      lda <uiClock
      sta <uiMark
      tst <uiSeeking
      bne AdvancePreview
      ldd <uiSecond
      std <uiTarget
AdvancePreview
      lda #1
      sta <uiSeeking
      sta <uiTick
      lda <uiArrow
      cmpa #8
      bne SeekAhead
      ldd <uiTarget
      subd #5
      bcc Preview
      clra
      clrb
      bra Preview
SeekAhead
      ldd <uiTarget
      addd #5
      bcs ArrowReturn
      ldx <uiTotal
      beq Preview
      cmpd <uiTotal
      blo Preview
      ldd <uiTotal
      subd #1
Preview
      std <uiTarget
      rts
ArrowRelease
      lda <uiArrow
      clr <uiArrow
      tst <uiSeeking
      bne SeekRelease
      cmpa #8
      lbeq CCT_Previous
      lbra CCT_NextSong
SeekRelease
      sta <uiRepeat
      ldd <uiTarget
      std <uiSecond
      clr <uiSeeking
      lda #2                   ; separate from a new file (1)
      sta <uiChange
      lda #$FF
      sta <abortFlag
      rts

*******************************************************************************
* Rewind the resident decoder only after normal queue cancellation.
* Enter in user state with U = data. No return. D/X/Y/CC scratch.
* The song blocks, filename and service still belong to this process.
* A real break supersedes the pending seek. A zero target simply
* restarts. Browse is closed, so borrow 1024 bytes of its unused
* names for two banks of 256 registers, one operation and one value
* per register. Zero operation means this register has not been set.
*******************************************************************************
CCT_SeekBegin
      ldd <uiSecond
      std <seekBase
      clr <uiChange
      lda <abortFlag
      cmpa #$FF
      lbne EXIT_DEALLOCATE_RAM
      tst <soundError
      lbne EXIT_DEALLOCATE_RAM
      clr <abortFlag
      lda <seekLoops
      sta vgmLoopCount,U
      clra
      clrb
      std <uiLastTick
      std <uiFraction
      sta <seekLatch
      leax uiNames,U
      ldy #512
SeekClear
      std ,X++
      leay -1,Y
      bne SeekClear
      ldd <uiSecond
      std <seekLeft
      inc <uiDirty
      lbra CCT_PLAYER_READY

; CCT_QUEUE has saved B,X,Y. Remember the latest value, with
; no chip writes or queue mappings during the silent decode.
; Bank 1 uses indices 256..511. Return via CCT_ACCEPTED with
; carry clear. U and source cursors preserved, A scratch.
CCT_Remember
      leax uiNames,U
      cmpb #CCT_GMC
      beq SeekGMC
      cmpb #CCT_OPL1
      bne SaveRegister
      leax 256,X
SaveRegister
      tfr B,A
      ldb <eventValue
      abx
      bra SaveValue
; SN76489 latch bytes have bit 7 set. Bits 6..4 select the
; register. Keep each latch followed by its continuation byte.
SeekGMC
      lda <eventValue+1
      bpl SeekData
      anda #$70
      sta <seekLatch
      bra SeekIndex
SeekData
      lda <seekLatch
      inca
SeekIndex
      tfr A,B
      abx
      lda #CCT_GMC
SaveValue
      sta ,X
      lda <eventValue+1
      sta 512,X
      lbra CCT_ACCEPTED

; Enter from CCT_WAIT_SAMPLES with X saved, Y at the next command.
; A wait may cross a second boundary. Keep excess ticks and samples
; for the next deadline, including the tail of a long $61 wait.
; Return with X/Y/U preserved. D scratch, carry means cancel/error.
CCT_SeekWait
      ldd <songTick
SeekSecond
      cmpd #60
      blo SeekMore
      subd #60
      ldx <seekLeft
      leax -1,X
      stx <seekLeft
      beq SeekReady
      bra SeekSecond
SeekMore
      std <songTick
      clrb
      puls X,PC
SeekReady
      puls X
      pshs D,X,Y
      ldd <samplesLeft
      pshs D
      clra
      clrb
      std <songTick
      std <samplesLeft
      bsr CCT_RestoreImage
      puls D
      std <samplesLeft
      puls D,X,Y
      std <songTick
      rts

; The first queue block holds the entire image. Use normal paced
; output, never a burst of direct port writes. Replay OPL3 mode
; first, key-on registers last. Restore the SN latch selected by
; the file so a subsequent continuation still updates that voice.
; User state, U preserved. D/X/Y scratch, carry from CCT_QUEUE.
CCT_RestoreImage
      leax uiNames,U
      ldy #$105
      lbsr SeekEmit
      bcs EmitDone
      ldy #$104
      lbsr SeekEmit
      bcs EmitDone
      ldy #0
EmitBank
      tfr Y,D
      cmpb #$B0
      blo EmitNext
      cmpb #$BF
      bls EmitSkip
EmitNext
      lbsr SeekEmit
      bcs EmitDone
EmitSkip
      leay 1,Y
      cmpy #512
      blo EmitBank
      ldy #$B0
EmitKeys
      lbsr SeekEmit
      bcs EmitDone
      leay 1,Y
      cmpy #$C0
      bne EmitCheck
      ldy #$1B0
EmitCheck
      cmpy #$1C0
      blo EmitKeys
      lda <vgmChipType
      cmpa #'G
      bne EmitOK
      clra
      ldb <seekLatch
      tfr D,Y
      leax D,X
      lda 512,X
      bpl EmitOK               ; no latch yet during an opening rest
      sta <eventValue+1
      ldb #CCT_GMC
      lbra CCT_QUEUE
EmitOK
      clrb
EmitDone
      rts
SeekEmit
      tfr Y,D
      stb <eventValue
      pshs X
      leax D,X
      ldb ,X
      beq EmitEmpty
      clr ,X                   ; do not repeat the OPL mode registers
      lda 512,X
      sta <eventValue+1
      puls X
      lbsr CCT_QUEUE
      rts
EmitEmpty
      clrb
      puls X,PC

*******************************************************************************
* CCT and some VGM files lack a sample total. At the end of decoding,
* the waits already counted for the queue give us the duration.
* Often this is before the first note. For a long song, switch from
* elapsed time to a bar when the final block is ready. No extra pass.
*
* User state, U = player. D/X/CC scratch. Preserve Y. Seeking
* restarts songTick at the target, so include that offset. Round up fractional
* seconds. Each 16-bit wrap adds 1092 seconds plus 16 ticks.
*******************************************************************************
CCT_Duration
      tst <seekLoops           ; no finite length for endless playback
      bmi DurationDone
      ldd <uiTotal
      bne DurationDone
      ldd <songTick
      ldx <seekBase
DurationWrap
      tst <uiWrap
      beq DurationFraction
      dec <uiWrap
      leax 1092,X
      addd #16
      bcc DurationWrap
      inc <uiWrap              ; carry means another full 65536 ticks
      bra DurationWrap
DurationFraction
      cmpd #60
      blo DurationTail
      subd #60
      leax 1,X
      bra DurationFraction
DurationTail
      cmpd #0
      bne DurationRound
      ldd <samplesLeft
      beq DurationSave
DurationRound
      leax 1,X
DurationSave
      stx <uiTotal
      inc <uiDirty
DurationDone
      rts

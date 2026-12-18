*******************************************************************************
* How much room does this output path have?
*
* User state, outside the audio service. Standard output may be a
* file. On RBF the same function number means disk size. Check the
* path type first. CoWin reports the current working area, which
* may be smaller than the screen. Never change it or read the keyboard.
*
* Entry: none. Return X = usable columns, Y = rows. Reserve the last
* column so the final character cannot wrap or scroll a one-row area.
* Carry set means skip the display, even if playback can continue.
* D and flags scratch. U and DP preserved. The 32 option bytes live
* on the caller's stack only during SS.Opt. This does not establish
* foreground ownership. A background job can share the same window.
*******************************************************************************
CCT_Window
      leas  -(PDSIZE-PD.OPT),S
      leax  ,S
      ldd   #$0100+SS.Opt
      os9   I$GetStt
      bcs   CCT_NoOptions
      lda   PD.DTP-PD.OPT,S
      cmpa  #DT.SCF
      bne   CCT_NoOptions
      leas  PDSIZE-PD.OPT,S
      ldd   #$0100+SS.ScSiz
      os9   I$GetStt
      bcs   CCT_NoWindow
      cmpy  #1
      blo   CCT_NoWindow
      cmpx  #2
      blo   CCT_NoWindow
      leax  -1,X              ; CMPX cleared carry, LEAX preserves it
      rts
CCT_NoOptions
      leas  PDSIZE-PD.OPT,S
CCT_NoWindow
      orcc  #1
      rts

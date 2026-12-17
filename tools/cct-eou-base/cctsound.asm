*******************************************************************************
* CCT Player sound delivery for NitrOS-9 Level II
*
* A disk transfer can keep cctplay off the CPU past a note's end. Give
* OS-9 the next few writes in advance. Clock can now deliver a key-off
* while Shell is running. The file decoder stays in cct_os9.asm.
*
* Read Prepare, Publish, IRQ and Stop in that order. IOMan supplies U
* throughout. Nothing here reads the player's data or changes its MMU.
*******************************************************************************
H6309 equ 1
      include os9.d
      include scf.d
      include cct.d

      mod End,Name,Drivr+Objct,ReEnt,Entry,MemSize
      fcb UPDAT.+SHARE.
Name  fcs "CCTSound"
      fcb 1

; One system path owns this storage. Only Publish moves Tail. Only IRQ
; moves Head. A record is deadline (2), operation (1), register:value (2).
Banks       equ 24           ; up to 38,400 writes, allocated as needed
Budget      equ 17           ; limit the work per clock interrupt
Window      equ $A000        ; system task slot 5, used only during Copy
      org V.SCF
Packet      rmb Vi.PkSz
HasIRQ      rmb 1
HasTimer    rmb 1
Owner       rmb 2
State       rmb 1
Chip        rmb 1
Slot        rmb 1
OldControl  rmb 1
OldPIA      rmb 1
Head        rmb 1
Tail        rmb 1
Count       rmb 1            ; complete blocks ready for playback
Limit       rmb 1
Tick        rmb 2
AtStart     rmb 1
Cursor      rmb 2
Keep        rmb 1            ; only set on a failed queue unmap
Blocks      rmb Banks        ; physical block numbers from F$AllRAM
BlocksEnd   equ .
NextEvent   rmb 2
CacheLimit  rmb 2
SystemBlock rmb 1
Cache       rmb 8*CCT_Record
CacheEnd    equ .
MemSize     equ .

Entry lbra Init
      lbra Unknown
      lbra Unknown
      lbra GetStat
      lbra SetStat
      lbra Term
Poll  fcb 0,1,10

*******************************************************************************
* Joining the OS-9 clock
*
* F$IRQ registers our poll entry. F$VIRQ tells Clock when to set its
* flag. If that second call fails, undo the first before returning.
*******************************************************************************
; System Init and Term. U = driver data, D/X/Y and flags scratch.
; Carry and B report OS errors. Remove the timer before the IRQ so a
; pending clock can never call a handler after its storage is freed.
Init  ; Copy must be able to run with system slot 5 switched out.
      leax Mapped,PCR
      cmpx #$C000
      bhs CheckData
      leax Restored,PCR
      cmpx #Window
      lbhi Invalid
CheckData
      cmpu #$C000
      bhs InitData
      leax MemSize,U
      cmpx #Window
      lbhi Invalid
InitData
      clra
      clrb
      leax Blocks,U
      ldb #Banks
Clear sta ,X+
      decb
      bne Clear
      std Owner,U
      std HasIRQ,U
      sta State,U
      sta Keep,U
      lda #$80
      sta Packet+Vi.Stat,U
      ldd #1
      std Packet+Vi.Rst,U
      leax Packet+Vi.Stat,U
      tfr X,D
      leax Poll,PCR
      leay IRQ,PCR
      os9 F$IRQ
      bcs Return
      inc HasIRQ,U
      ldd #1
      ldx #1
      leay Packet,U
      os9 F$VIRQ
      bcc Ready
      pshs CC,B
      bsr RemoveIRQ
      puls CC,B,PC
Ready inc HasTimer,U
OK    clrb
Return rts

Term  lbsr Stop
      tst HasTimer,U
      beq RemoveIRQ
      ldx #0
      leay Packet,U
      os9 F$VIRQ
      bcs Return
      clr HasTimer,U
RemoveIRQ
      tst HasIRQ,U
      beq OK
      leax Packet+Vi.Stat,U
      tfr X,D
      ldx #0
      leay IRQ,PCR
      os9 F$IRQ
      bcs Return
      clr HasIRQ,U
      bra OK

Unknown ldb #E$UnkSvc
      bra Error
Invalid ldb #E$BMode
      bra Error
Busy  ldb #E$DevBsy
Error orcc #1
      rts

; One player at a time
;
; SCF passes A = status code, Y = system path, U = driver data.
; PD.RGS points to the caller's saved registers for this call only.
; Return carry and B on failure. D/X/Y scratch. Close also runs if
; IOMan closes the path on behalf of a terminating player.
GetStat
      cmpy Owner,U
      lbne Busy
      cmpa #CCT_Borrow
      lbeq Borrow
      cmpa #CCT_Status
      lbne Unknown
      ldy PD.RGS,Y
      clra
      ldb State,U
      std R$X,Y
      bra OK
SetStat
      cmpa #SS.Open
      beq Open
      cmpy Owner,U
      lbne Busy
      cmpa #SS.Close
      beq Close
      ldy PD.RGS,Y
      cmpa #CCT_Stop
      beq Cancel
      cmpa #CCT_Prepare
      lbeq Prepare
      cmpa #CCT_Publish
      lbeq Publish
      bra Unknown
Open  ldd Owner,U
      lbne Busy
      sty Owner,U
      lbra OK

; Always stop delivery, even if the player could not clear its last
; mapping. In that exceptional case Tail still belongs to the writer.
; Leave one block allocated to prevent reuse through a stale mapping.
Cancel
      ldx R$X,Y
      lbeq Stop
      leax Blocks,U
      ldb Tail,U
      lda B,X
      sta Keep,U
      lbra Stop

; Only the last close releases physical RAM. Retain blocks for reuse
; between tracks. Stop excludes the IRQ before F$DelRAM can release any.
Close lbsr Stop
      leay Blocks,U
Free  ldb ,Y
      beq Closed
      cmpb Keep,U
      beq SkipFree
      clra
      tfr D,X
      ldb #1
      os9 F$DelRAM
      bcs ReturnFree
SkipFree
      clr ,Y+
      leax BlocksEnd,U
      pshs X
      cmpy ,S++
      blo Free
Closed
      clra
      clrb
      std Owner,U
ReturnFree
      rts

; Set up one track before the first deadline
;
; X in the saved frame holds slot and chip. Validate the combination
; before selecting hardware. Save just the CART audio bit and the PSG
; control byte. No OS calls while the bus is selected. The user process
; handles OPL detection and its reset delay with interrupts enabled.
Prepare
      tst State,U
      lbne Busy
      ldd R$X,Y
      cmpb #CCT_OPL0
      bne Cartridge
      cmpa #4
      lbne Invalid
      bra Config
Cartridge
      cmpa #4
      lbhs Invalid
      cmpb #CCT_PSG
      beq Config
      cmpb #CCT_GMC
      lbne Invalid
Config
      sta Slot,U
      stb Chip,U
      ldx #Window
      stx Cursor,U
      leax CacheEnd,U
      stx NextEvent,U
      stx CacheLimit,U
      clr Head,U
      clr Tail,U
      clr Count,U
      pshs CC
      orcc #$50
      lda >$FF23
      anda #8
      sta OldPIA,U
      lda >$FF23
      ora #8
      sta >$FF23
      tst R$Y,Y
      beq RouteDone
      lda >mpi_reg
      tfr A,B
      ora #$0F
      sta >mpi_reg
      lbrn RouteDone
      lda Slot,U
      sta >mmmpi_extended_reg
      stb >mpi_reg
RouteDone
      lda Chip,U
      cmpa #CCT_OPL0
      beq ConfigDone
      lbsr SelectSlot
      lda Chip,U
      cmpa #CCT_PSG
      bne InitGMC
      lda >psg_control_reg
      sta OldControl,U
      lda R$Y+1,Y
      anda #1
      sta >psg_control_reg
      bra InitDone
InitGMC
      lbsr SN76489_ALL_SOUND_OFF
InitDone
      stb >mpi_reg
ConfigDone
      lda #CCT_Filling
      sta State,U
      puls CC
      lbra OK

*******************************************************************************
* Giving the decoder a block and handing it back to the clock
*
* A disk job may keep the player waiting much longer than one tick.
* Allocate ordinary 8 KiB blocks rather than reserving scarce system
* pages. Only the driver owns the list. Tail is private to the decoder
* until Publish increments Count. IRQ returns space by advancing Head.
*******************************************************************************
; System GetStat. Y = owner path. Return physical block in saved X,
; carry/B on error. D,X,Y scratch, U preserved. IRQ can only make more
; room during F$AllRAM. A busy player sleeps with interrupts enabled.
Borrow
      lda State,U
      lbeq Inactive
      cmpa #CCT_Running
      lbhi Inactive
      ldb Count,U
      cmpb #Banks
      lbhs Busy
      leax Blocks,U
      ldb Tail,U
      abx
      clra
      ldb ,X
      bne GiveBlock
      ldb #1
      os9 F$AllRAM
      bcs ReturnBlock
      stb ,X
GiveBlock
      ldy PD.RGS,Y
      std R$X,Y
      lbra OK
ReturnBlock
      rts

; System SetStat. Saved X = 1 marks the final block. D,X,Y scratch.
; Mask only this publication. No OS calls. Start when the entire song
; fits or all banks are full. The end marker bounds a partial block.
Publish
      pshs CC
      orcc #$50
      lda State,U
      beq Rejected
      cmpa #CCT_Running
      bhi Rejected
      ldb Count,U
      cmpb #Banks
      bhs Rejected
      leax Blocks,U
      ldb Tail,U
      tst B,X
      beq Rejected
      incb
      cmpb #Banks
      blo SaveTail
      clrb
SaveTail
      stb Tail,U
      inc Count,U
      cmpa #CCT_Running
      beq Published
      ldb Count,U
      cmpb #Banks
      beq Start
      ldx R$X,Y
      beq Published
Start lda #1
      sta AtStart,U
      ldd #$FFFF
      std Tick,U
      ldd #1
      std Packet+Vi.Cnt,U
      lda #CCT_Running
      sta State,U
Published
      puls CC
      lbra OK
Rejected
      puls CC
Inactive
      ldb #E$NotRdy
      lbra Error

*******************************************************************************
* Playing the next group of writes on an OS-9 clock tick
*
* A transfer can delay the user process. Clock only needs the records
* already published. Deliver due writes, then let the other drivers run.
*******************************************************************************
; System IRQ, U = driver data. D/X/Y scratch. Restore incoming masks,
; return carry clear to acknowledge our packet. Each pass handles at most
; Budget records in file order. Late writes stay at the head for next tick.
; No parsing, memory allocation, sleeping or system calls in this routine.
; 17 writes kept a 61-write burst below 2.7 ms per pass on an emulated
; NTSC HD6309 at 1.78 MHz. A larger budget delays keyboard and disk service.
; End and starvation add one fixed mute sequence before we return.
IRQ   lda #$80
      sta Packet+Vi.Stat,U
      lda State,U
      cmpa #CCT_Running
      lbne OK
      pshs CC
      orcc #$50
      ldd Tick,U
      addd #1
      std Tick,U
      lda #Budget
      sta Limit,U
      ldx NextEvent,U
Next  cmpx CacheLimit,U
      blo CheckTime
      tst Count,U
      lbeq Starved
      lbsr Copy
CheckTime
      ; Most tracks fit their opening writes into one pass. If a long
      ; instrument setup has already eaten the entire first wait, start
      ; that wait here. Otherwise keep the original time line. Only do
      ; this once, never at a loop or when the 16-bit clock wraps.
      tst AtStart,U
      beq Compare
      ldd ,X
      beq Due
      clr AtStart,U
      cmpd Tick,U
      bhs Compare
      bra Later
Compare
      ldd ,X
      subd Tick,U
      ; Test the sign of the difference, including across $7FFF and $FFFF.
      beq Due
      lbpl Later
Due
      lda 2,X
      cmpa #CCT_End
      lbeq Complete
      cmpa #CCT_Gap
      beq Advance
      lbsr WriteChip
Advance
      leax CCT_Record,X
      dec Limit,U
      lbne Next

      bra SaveEvent

; Clock decrements our own countdown each tick. If the next write is
; five ticks away, ask for one callback then. New events can only go
; behind it. Seed Tick one short because IRQ increments it on entry.
Later std Packet+Vi.Cnt,U
      ldd ,X
      subd #1
      std Tick,U
SaveEvent
      stx NextEvent,U
      bra IRQDone
Starved
      lda #CCT_Empty
      bra Silence
Complete
      lda #CCT_Done
Silence
      sta State,U
      lbsr Mute
IRQDone
      puls CC
      lbra OK

*******************************************************************************
* Reading ahead inside the driver
*
* Mapping every pair separately held the CPU for 4.19 ms in a burst.
* Fetch eight records at once. Exactly 200 such groups fit in a block.
* The last may contain padding. CCT_End stops us before we use it.
*******************************************************************************
; IRQ only, masks already set. X returns the first record, Y the limit,
; D scratch, U preserved. Follow F$Move. Save the system DAT byte for
; slot 5 and restore it before touching the stack, which may be there.
; Init checked the location of this code and its data before registration.
; CopyPair moves 20 words. The mapping lasted 273 us in HD6309 MAME.
; Do not increase the group size without checking disk interrupt latency.
Copy  ldx >D.SysDAT
      lda 11,X
      sta SystemBlock,U
      leax Blocks,U
      ldb Head,U
      ldb B,X
      ldx Cursor,U
      leay Cache,U
Mapped
      stb >$FFA5
CopyPair
      ldd ,X++
      std ,Y++
      cmpy CacheLimit,U
      blo CopyPair
      lda SystemBlock,U
      sta >$FFA5
Restored
      cmpx #Window+CCT_Bytes
      blo SaveCursor
      ldx #Window
      dec Count,U           ; the final eight are safe in our private copy
      inc Head,U
      lda Head,U
      cmpa #Banks
      blo SaveCursor
      clr Head,U
SaveCursor
      stx Cursor,U
      leax Cache,U
      rts

*******************************************************************************
* One chip write, one slot selection
*
* A floppy may need the MPI between notes. Read the current slot on
* every transaction. Preserve the high nibble and restore the whole
* byte after the data write. LBRN gives the ports time to settle.
*******************************************************************************
; SelectSlot saves the live MPI selection in B. X points to
; the current record. Only D and flags change. IRQ/FIRQ already masked.
SelectSlot
      ldb >mpi_reg
      tfr B,A
      anda #$F0
      ora Slot,U
      sta >mpi_reg
      rts
WriteChip
      bsr SelectSlot
      lda Chip,U
      cmpa #CCT_PSG
      beq WritePSG
      cmpa #CCT_GMC
      beq WriteGMC
      lda 2,X
      cmpa #CCT_OPL1
      beq BankOne
      lda 3,X
      sta >ymf_rsel_0
      lbrn WriteChip
      lda 4,X
      sta >ymf_data_0
      bra Restore
BankOne
      lda 3,X
      sta >ymf_rsel_1
      lbrn WriteChip
      lda 4,X
      sta >ymf_data_1
      bra Restore
WritePSG
      lda 3,X
      sta >psg_ym_reg_select
      lbrn WriteChip
      lda 4,X
      sta >psg_ym_data_port
      bra Restore
WriteGMC
      lda 4,X
      sta >gmc_register
      lbrn WriteChip
Restore
      lbrn WriteChip
      stb >mpi_reg
      rts

*******************************************************************************
* Returning the sound hardware
*
* End of song, an empty queue, BREAK and last close all lead here.
* Finish at the last deadline even if the user process is still asleep.
*******************************************************************************
; Stop also handles BREAK and Close. Silence once before restoring the
; hardware. U = driver storage. D/X/flags scratch. No blocking operation.
Stop  pshs CC
      orcc #$50
      lda State,U
      beq Stopped
      cmpa #CCT_Done
      bhs Reset
      bsr Mute
Reset clr State,U
Stopped
      puls CC
      lbra OK
Mute  bsr SelectSlot
      pshs B
      lda Chip,U
      cmpa #CCT_PSG
      beq QuietPSG
      cmpa #CCT_GMC
      beq QuietGMC
      bsr OPL_ALL_SOUND_OFF
      bra RestorePIA
QuietGMC
      lbsr SN76489_ALL_SOUND_OFF
      bra RestorePIA
QuietPSG
      lda #7
      sta >psg_ym_reg_select
      lbrn QuietPSG
      lda >psg_ym_data_port
      ora #$3F
      sta >psg_ym_data_port
      lda OldControl,U
      sta >psg_control_reg
RestorePIA
      puls B
      stb >mpi_reg
      lda >$FF23
      anda #$F7
      ora OldPIA,U
      sta >$FF23
      rts

; Todd Wallace's key-off sequence from Ed Snider. First set the release
; rate on both banks, then silence nine channels on each. The fixed
; register counts bound this work even on an interrupted track.
OPL_ALL_SOUND_OFF
      ; shut off the various operators, channels, sustain, etc
      ; HUGE THANKS TO ED SNIDER FOR PROVIDNG ME WITH THIS METHOD
      lda   #$05
      ldb   #%00000001              ; set ymf-262 top opl3 compatibility
      sta   >ymf_rsel_1  ; OPL3 MODE BIT ONLY EXISTS IN THIS SECOND SET OF REGISTERS
      lbrn  OPL_ALL_SOUND_OFF
      stb   >ymf_data_1  ; OPL3 MODE BIT ONLY EXISTS IN THIS SECOND SET OF REGISTERS
      lbrn  OPL_ALL_SOUND_OFF

      ; make sure all channels 2 op
      lda   #$04                    ; connection sel
      clrb
      sta   >ymf_rsel_1
      lbrn  OPL_ALL_SOUND_OFF
      stb   >ymf_data_1
      lbrn  OPL_ALL_SOUND_OFF

      ; set sustain/release levels prioer to key off
      leax  sustainRelease,PCR
      ldb   #18
      stb   Limit,U
      ldb   #$0F
OPL_ALL_SOUND_OFF_RESET_1_NEXT
      lda   ,X+
      sta   >ymf_rsel_0
      lbrn  OPL_ALL_SOUND_OFF
      stb   >ymf_data_0
      lbrn  OPL_ALL_SOUND_OFF
      sta   >ymf_rsel_1
      lbrn  OPL_ALL_SOUND_OFF
      stb   >ymf_data_1
      dec   Limit,U
      bne   OPL_ALL_SOUND_OFF_RESET_1_NEXT

      ; key off on all channels
      lda   #$B0
      ldb   #9
      stb   Limit,U
      clrb
OPL_ALL_SOUND_OFF_RESET_2_NEXT
      sta   >ymf_rsel_0
      lbrn  OPL_ALL_SOUND_OFF
      stb   >ymf_data_0
      lbrn  OPL_ALL_SOUND_OFF
      sta   >ymf_rsel_1
      lbrn  OPL_ALL_SOUND_OFF
      stb   >ymf_data_1
      lbrn  OPL_ALL_SOUND_OFF
      inca
      dec   Limit,U
      bne   OPL_ALL_SOUND_OFF_RESET_2_NEXT

      rts
sustainRelease          FCB   $80,$83,$81,$84,$82,$85,$88,$8B,$89,$8C,$8A,$8D,$90,$93,$91,$94,$92,$95

; Silence the four GMC voices. Keep B for the caller's slot restore.
SN76489_ALL_SOUND_OFF
      lda #$9F
      sta >gmc_register
      lbrn SN76489_ALL_SOUND_OFF
      lbrn SN76489_ALL_SOUND_OFF
      lda #$BF
      sta >gmc_register
      lbrn SN76489_ALL_SOUND_OFF
      lbrn SN76489_ALL_SOUND_OFF
      lda #$DF
      sta >gmc_register
      lbrn SN76489_ALL_SOUND_OFF
      lbrn SN76489_ALL_SOUND_OFF
      lda #$FF
      sta >gmc_register
      lbrn SN76489_ALL_SOUND_OFF
      rts
      emod
End   equ *

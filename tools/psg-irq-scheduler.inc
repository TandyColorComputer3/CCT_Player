; User-state producer. The normal path uses SCF. OPL_PAGED transports the
; same register values through the temporary OS-9 service set up by its
; parent. The IRQ never reads the process map. X/Y stream cursors and U
; survive these calls. D/CC scratch, no interrupt masking. On a full ring
; start once, then park and retry without dropping the pending event.
        ifdef OPL_WORKER_WAIT
        ifndef OPL_PAGED
        error Worker wait needs the private status service
        endc
        ifndef OPL_ASSIST
        error Worker wait needs assisted drain
        endc
        endc
        ifdef OPL_PAGED
        include tools/opl-paged.def
CCT_SetStatus macro
      os9 OPL_Service
      endm
CCT_GetStatus macro
      clrb
      os9 OPL_Service
      endm
        else
CCT_SetStatus macro
      os9 I$SetStt
      endm
CCT_GetStatus macro
      os9 I$GetStt
      endm
        endc
        ifdef OPL_IRQ
        ifdef OPL_OPEN_PROBE
        ifdef OPL_TINY_PROBE
        ifdef OPL_PROBE_6
PSG_CLOCK_NAME fcc "/opx6"
        else
        ifdef OPL_PROBE_5
PSG_CLOCK_NAME fcc "/opx5"
        else
        ifdef OPL_PROBE_4
PSG_CLOCK_NAME fcc "/opx4"
        else
PSG_CLOCK_NAME fcc "/opxt"
        endc
        endc
        endc
        else
PSG_CLOCK_NAME fcc "/opxp"
        endc
        else
PSG_CLOCK_NAME fcc "/opls"
        endc
        else
        ifdef GMC_IRQ
PSG_CLOCK_NAME fcc "/gmcs"
        else
PSG_CLOCK_NAME fcc "/psgs"
        endc
        endc
      fcb 13
PSG_QUEUE_OPEN
      pshs x,y
      lda clockPath,u
      bpl PSG_QUEUE_OPENED
      ; OPL uses fixed virtual slot 5. GMC/PSG honor their physical slot
      ; options and reject an unsupported selection before hardware access.
        ifdef OPL_IRQ
      lda #4
        else
        ifdef GMC_IRQ
      lda mpiGMC,u
        else
      lda mpiPSG,u
        endc
      anda #3
        endc
        ifdef OPL_IRQ
      cmpa #4
        else
        ifdef GMC_IRQ
      cmpa #0
        else
      cmpa #1
        endc
        endc
      beq PSG_QUEUE_SLOT_OK
      ldb #E$BMode
      lbra PSG_CLOCK_ERROR
PSG_QUEUE_SLOT_OK
        ifdef OPL_PAGED
      ; The waiting parent installed the service before F$Fork. Claim
      ; its single producer position before requesting any song RAM.
      ldb #OPL_Claim
      os9 OPL_Service
      lbcs PSG_CLOCK_ERROR
      clra
        else
      leax PSG_CLOCK_NAME,pcr
      lda #UPDAT.
      os9 I$Open
      lbcs PSG_CLOCK_ERROR
        endc
      sta clockPath,u
PSG_QUEUE_OPENED
      clrb
      puls x,y,pc
PSG_CLOCK_START
      pshs x,y
      lbsr PSG_QUEUE_OPEN
      lbcs PSG_CLOCK_ERROR
        ifdef OPL_IRQ
      ; User state: select OPL2/OPL3 mode before any queued note can start.
      ; X=1 for OPL3, 2 for OPL2. The driver performs bounded writes.
      clra
      ldb vgmChipType,u
      cmpb #1
      beq PSG_OPL_MODE_OK
      cmpb #2
      lbne PSG_CLOCK_ERROR_MODE
PSG_OPL_MODE_OK
      tfr d,x
      lda clockPath,u
      ldb #$83
      CCT_SetStatus
      lbcs PSG_CLOCK_ERROR
        endc
      clra
      clrb
      std clockDeadline,u
      std clockDeadline+2,u
      std clockTarget,u
      std clockTarget+2,u
      std clockFraction,u
      std queueLast,u
      clr queueStarted,u
      clr clockBurst,u
      lbra PSG_CLOCK_RETURN
PSG_CLOCK_ERROR
      stb clockError,u
      lda #1
      sta abortFlag,u
      orcc #1
PSG_CLOCK_RETURN
      puls x,y,pc
        ifdef OPL_IRQ
PSG_CLOCK_ERROR_MODE
      ldb #E$BMode
      bra PSG_CLOCK_ERROR
        endc

; Final close cancels consumption and releases any remaining owned memory.
; Normal playback stops before restoring hardware and closes after unmapping.
; IOMan also invokes Close on fatal exit. Final detach removes registration.
PSG_CLOCK_CLOSE
      pshs cc,d,x,y
      lda clockPath,u
      bmi PSG_CLOCK_CLOSED
        ifdef OPL_PAGED
      ; With a live parent, leave final teardown to it after F$Wait.
      ; If orphaned, release directly. F$SRtMem uses the saved U field.
      pshs u
      ldb #OPL_Drop
      os9 OPL_Service
      puls u
        else
      os9 I$Close
        endc
      bcs PSG_CLOCK_CLOSED
      lda #$ff
      sta clockPath,u
PSG_CLOCK_CLOSED
      puls cc,d,x,y,pc

; User context, no interrupt mask: bound parsing before a cooperative yield.
; OPL bursts need enough producer work to keep ahead of the 16-write IRQ;
; other processes can still preempt on interrupts. Clobbers A/CC, preserves X.
; Check abort on every call and propagate F$Sleep failure in B/carry.
PSG_CLOCK_BUDGET
      inc clockBurst,u
      lda clockBurst,u
        ifdef OPL_IRQ
        ifdef OPL_FAST_YIELD_DIAG
      cmpa #255
        else
      cmpa #128
        endc
        else
      cmpa #32
        endc
      blo PSG_CLOCK_OK
      clr clockBurst,u
      pshs x
      ldx #1
      os9 F$Sleep
      puls x
      bcs PSG_CLOCK_DONE
PSG_CLOCK_OK
      tst abortFlag,u
      bne PSG_CLOCK_ABORT
      andcc #$fe
PSG_CLOCK_DONE rts
PSG_CLOCK_ABORT
      orcc #1
      rts

; D=register:value. The saved event survives OS error B and all retry calls.
; Full is recoverable only in Loading/Running; underrun/stopped fail closed.
PSG_QUEUE_EVENT
      pshs x,y,d
PSG_QUEUE_RETRY
      tst abortFlag,u
      lbne PSG_QUEUE_ABORT
      ldy ,s
      ldx clockTarget+2,u
      lda clockPath,u
        ifdef OPL_IRQ
      ldb oplKind,u
      beq PSG_OPL_BANK_ZERO
      cmpb #1
      beq PSG_OPL_BANK_ONE
      cmpb #$fe
      beq PSG_OPL_WAIT_MARKER
      ldb #$8a             ; timed end marker
      bra PSG_OPL_APPEND
PSG_OPL_WAIT_MARKER
      ldb #$89
      bra PSG_OPL_APPEND
PSG_OPL_BANK_ONE
      ldb #$88             ; bank 1 retains all eight register bits
      bra PSG_OPL_APPEND
PSG_OPL_BANK_ZERO
        endc
      ldb #$80
        ifdef OPL_IRQ
PSG_OPL_APPEND
        endc
      CCT_SetStatus
      bcc PSG_QUEUE_ACCEPTED
      cmpb #E$DevBsy
      lbne PSG_QUEUE_ERROR
      tst queueStarted,u
      bne PSG_QUEUE_STATUS
      lbsr PSG_QUEUE_START
      lbcs PSG_QUEUE_ERROR
PSG_QUEUE_STATUS
      lda clockPath,u
      ldb #$80
      CCT_GetStatus
      lbcs PSG_QUEUE_ERROR
      cmpx #1
      bne PSG_QUEUE_FAILED
        ifdef OPL_DEADLINE_DIAG
      ; OPL-only experiment, user state. A status snapshot can lag the IRQ;
      ; retry immediately if it already reports space. When full, obtain the
      ; driver's atomic tick/last-deadline snapshot. A <32 tick horizon (or
      ; already overdue) gets a cooperative F$Sleep(1) yield; larger horizons
      ; retain F$Sleep(2). No guarantee of dispatch before a deadline is
      ; implied. X/Y/D/CC scratch; error B propagates through common cleanup.
      cmpy #240
      blo PSG_QUEUE_RETRY
      lda clockPath,u
      ldb #$82
      CCT_GetStatus
      lbcs PSG_QUEUE_ERROR
      tfr y,d
      pshs x
      subd ,s++
      bmi PSG_DEADLINE_URGENT
      cmpd #32
      blo PSG_DEADLINE_URGENT
      ldx #2
      bra PSG_DEADLINE_SLEEP
PSG_DEADLINE_URGENT
      ldx #1
PSG_DEADLINE_SLEEP
      os9 F$Sleep
      lbcs PSG_QUEUE_ERROR
      lbra PSG_QUEUE_RETRY
        else
        ifdef OPL_RECHECK_DIAG
      ; User process, diagnostic OPL build only. I$GetStt returns Y=the
      ; instantaneous queue count. The failed append may have raced the
      ; consumer, so retry immediately when the snapshot already shows room;
      ; otherwise retain the existing bounded F$Sleep. No IRQ mask, map
      ; change or extra system call. X/Y remain scratch as on this path.
      ; A subsequent IRQ or competing scheduling may still delay the retry.
      cmpy #240
      blo PSG_QUEUE_RETRY
        endc
      ; User context: full ring is backpressure, not a reason to mask IRQs.
      ; Dense OPL retries in one tick unless the private service reports
      ; enough time before the next write for a longer wait.
      ; PSG/GMC retain the existing four-tick retry. EOU F$Sleep N resumes
      ; after N-1 ticks; signal/error carry returns to PSG_QUEUE_ERROR.
        ifdef OPL_IRQ
        ifdef OPL_FAST_YIELD_DIAG
      ldx #1
        else
        ifdef OPL_WORKER_WAIT
      lbsr OPL_WorkerWait
      bne PSG_QUEUE_ABORT
        else
      ldx #2
        endc
        endc
        else
      ldx #5
        endc
PSG_QUEUE_RETRY_SLEEP
      os9 F$Sleep
      lbcs PSG_QUEUE_ERROR
      bra PSG_QUEUE_RETRY
        endc
PSG_QUEUE_ACCEPTED
      ldd clockTarget+2,u
      std queueLast,u
      clrb
      leas 2,s
      puls x,y,pc
PSG_QUEUE_FAILED
      ldb #E$NotRdy
PSG_QUEUE_ERROR
      stb clockError,u
      lda #1
      sta abortFlag,u
PSG_QUEUE_ABORT
      orcc #1
      leas 2,s
      puls x,y,pc
PSG_QUEUE_START
        ifdef OPL_PRIME
; User context. Ask the owning driver to send at most 32 groups of 16
; setup writes before starting the clock. X=0 ends setup early. A/B/CC
; scratch, X/Y/U preserved. Check cancellation between groups. Preserve
; carry/B on an OS error so the normal stop and close path handles it.
      ldb #32
      pshs x,y,b
OPL_PrimeGroup
      tst abortFlag,u
      beq OPL_PrimeRequest
      comb
      ldb #S$Intrpt
      bra OPL_PrimeExit
OPL_PrimeRequest
      lda clockPath,u
      ldb #$8b
      CCT_SetStatus
      bcs OPL_PrimeExit
      cmpx #0
      beq OPL_PrimeExit
      dec ,s
      bne OPL_PrimeGroup
OPL_PrimeExit
      leas 1,s
      puls x,y
      bcs PSG_QUEUE_START_DONE
        endc
      lda clockPath,u
      ldb #$81
      CCT_SetStatus
      bcs PSG_QUEUE_START_DONE
      inc queueStarted,u
PSG_QUEUE_START_DONE rts

; Natural EOF only: publish timed terminal, start a short stream, then drain.
; Signals cancel through common cleanup; never drain an error/abort path.
PSG_QUEUE_FINISH
        ifdef OPL_IRQ
      lda #$ff
      sta oplKind,u
        endc
      ldd #$ff00
      lbsr PSG_QUEUE_EVENT
      bcs PSG_QUEUE_FINISH_DONE
      pshs x,y
      tst queueStarted,u
      bne PSG_QUEUE_DRAIN
      bsr PSG_QUEUE_START
      lbcs PSG_CLOCK_ERROR
PSG_QUEUE_DRAIN
      tst abortFlag,u
      bne PSG_QUEUE_DRAIN_ABORT
        ifdef OPL_ASSIST
        ifndef OPL_WORKER_WAIT
      ; User state. With no more appends, give SCF one chance per wake
      ; to help IRQ with already due writes. D/X/Y scratch, U preserved.
      lda clockPath,u
      ldb #$8c
      CCT_SetStatus
      lbcs PSG_CLOCK_ERROR
        endc
        endc
      lda clockPath,u
      ldb #$80
      CCT_GetStatus
      lbcs PSG_CLOCK_ERROR
      cmpx #2
      beq PSG_QUEUE_DRAIN_DONE
      cmpx #1
      bne PSG_QUEUE_DRAIN_ERROR
        ifdef OPL_ASSIST
        ifdef OPL_WORKER_WAIT
      bsr OPL_WorkerWait
      bne PSG_QUEUE_DRAIN_ABORT
        else
      ldx #2
        endc
        else
      ; The terminal is queued: only completion reporting waits here.
      ; Four-tick polling reduces calls without delaying any sound event.
      ldx #5
        endc
PSG_QUEUE_DRAIN_SLEEP
      os9 F$Sleep
      lbcs PSG_CLOCK_ERROR
      bra PSG_QUEUE_DRAIN
PSG_QUEUE_DRAIN_ERROR
      ldb #E$NotRdy
      lbra PSG_CLOCK_ERROR
PSG_QUEUE_DRAIN_DONE
      clrb
      puls x,y,pc
PSG_QUEUE_DRAIN_ABORT
      orcc #1
      puls x,y,pc
PSG_QUEUE_FINISH_DONE rts

        ifdef OPL_WORKER_WAIT
; User process after a successful running-status call. D=remaining
; VIRQ ticks, U=worker data. Return X for F$Sleep and Z clear if a
; signal requested cancellation. Preserve Y/U. D/CC scratch, no mask.
; The private driver owns the deadline. Sleep at most four ticks,
; aiming four ticks early. We measured up to 62 ms of preemption
; between snapshot and sleep in the first trial (see OPL-WORKER-POLLING).
; EOU sleeps X-1 ticks. X=2 keeps the normal retry for imminent work.
OPL_WorkerWait
      ldx #2
      cmpd #6
      blo OPL_WaitCheck
      subd #3
      tfr d,x
      cmpx #5
      bls OPL_WaitCheck
      ldx #5
OPL_WaitCheck
      tst abortFlag,u
      rts
        endc

; D=unsigned samples. Preserve exact fractional samples across waits/loops.
; Ceil only event deadlines. Every 4096 ticks of silence publish a no-op;
; one VGM wait adds <=90 ticks, so modular forward comparisons stay bounded.
PSG_CLOCK_WAIT
      pshs x,y
      ldx #0
PSG_CLOCK_DIVIDE
      cmpd #PSG_SAMPLES_PER_TICK
      blo PSG_CLOCK_REMAINDER
      subd #PSG_SAMPLES_PER_TICK
      leax 1,x
      bra PSG_CLOCK_DIVIDE
PSG_CLOCK_REMAINDER
      addd clockFraction,u
      cmpd #PSG_SAMPLES_PER_TICK
      blo PSG_CLOCK_STORE
      subd #PSG_SAMPLES_PER_TICK
      leax 1,x
PSG_CLOCK_STORE
      std clockFraction,u
      tfr x,d
      addd clockDeadline+2,u
      std clockDeadline+2,u
      std clockTarget+2,u
      ldd clockFraction,u
      beq PSG_QUEUE_GAP
      ldd clockTarget+2,u
      addd #1
      std clockTarget+2,u
PSG_QUEUE_GAP
      ldd clockTarget+2,u
      subd queueLast,u
      cmpd #4096
      blo PSG_QUEUE_WAIT_DONE
        ifdef OPL_IRQ
      lda #$fe
      sta oplKind,u
        endc
      ldd #$fe00
      lbsr PSG_QUEUE_EVENT
      lbcs PSG_CLOCK_RETURN
PSG_QUEUE_WAIT_DONE
      lbsr PSG_CLOCK_BUDGET
      puls x,y,pc

; User-state adapters retain the original loader's register contract. Every
; block remains owned by /psgs until released, so F$Exit's I$Close can clear
; maps and free allocations even after a fatal signal. Only scalar block IDs
; and logical bases cross SCF; no pointer into player data is retained.
; B=1 -> D=allocated physical block; preserve X/Y/U, error B and carry.
PSG_OWN_ALLOC
      pshs x,y,u
      ldu <uRegImage
        ifdef OPL_DIAG
      ; User context, diagnostic only: distinguish the device open from the
      ; owned F$AllRAM SetStat. U is process data; no IRQ or timing path.
      lda #5
      sta diagRamStage,u
        endc
      lbsr PSG_QUEUE_OPEN
      bcs PSG_ALLOC_RETURN
        ifdef OPL_DIAG
      lda #6
      sta diagRamStage,u
        endc
      lda clockPath,u
      ldb #$84
      CCT_SetStatus
      bcs PSG_ALLOC_RETURN
      tfr x,d
PSG_ALLOC_RETURN
      puls x,y,u,pc
; X=owned block, B=1 -> U=logical base; preserve original D/X/Y on success.
PSG_OWN_MAP
      pshs d,x,y,u
      ldu <uRegImage
      lda clockPath,u
      ldb #$85
      CCT_SetStatus
      bcs PSG_RESOURCE_ERROR
      tfr y,u
      puls d,x,y
      leas 2,s
      rts
; U=logical base, B=1; preserve D/X/Y/U on success. Only remove an owned map.
PSG_OWN_CLEAR
      pshs d,x,y,u
      tfr u,x
      ldu <uRegImage
      lda clockPath,u
      ldb #$86
      CCT_SetStatus
      bra PSG_RESOURCE_RESULT
; X=owned physical block, B=1; driver rejects release while still mapped.
PSG_OWN_FREE
      pshs d,x,y,u
      ldu <uRegImage
      lda clockPath,u
      ldb #$87
      CCT_SetStatus
PSG_RESOURCE_RESULT
      bcc PSG_RESOURCE_RETURN
PSG_RESOURCE_ERROR
      stb 1,s
PSG_RESOURCE_RETURN
      puls d,x,y,u,pc
; Cancel delivery before user hardware restoration, retaining memory ownership
; until loader mappings and allocations have been released. Close is final.
PSG_QUEUE_STOP
      pshs cc,d,x,y
      lda clockPath,u
      bmi PSG_QUEUE_STOPPED
      ldb #$82
      CCT_SetStatus
PSG_QUEUE_STOPPED
      puls cc,d,x,y,pc

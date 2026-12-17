; One music record, in 6809 byte order
;
; Bytes 0..1 are the deadline, 2 selects the chip or marker, 3..4 are
; register and value (GMC uses byte 4). No process addresses cross the path.
; 1,600 records fit even at $E000 without touching I/O at $FF00.
CCT_Record     equ   5
CCT_Bytes      equ   1600*CCT_Record
CCT_Borrow     equ   $81      ; GetStat returns X = physical block to fill
CCT_Publish    equ   $88      ; SetStat X = 1 for the last block, else 0
CCT_OPL0       equ   $80
CCT_OPL1       equ   $81
CCT_GMC        equ   $82
CCT_PSG        equ   $83
CCT_End        equ   $84      ; silence at the final deadline
CCT_Gap        equ   $85      ; advance across a long rest without a write
CCT_Prepare    equ   $86      ; X = slot:chip, Y = Mega Mini present:PSG clock
CCT_Stop       equ   $87      ; X = 0, or 1 if queue unmap failed
CCT_Status     equ   $80      ; GetStat returns X = state
CCT_Idle       equ   0
CCT_Filling    equ   1
CCT_Running    equ   2
CCT_Done       equ   3
CCT_Empty      equ   4
CCT_MaxGap     equ   4096     ; keep successive ticks within a signed word

; Definitions/equates
mpi_reg           	EQU   $FF7F
ymf_status        	EQU   ymf_rsel_0
ymf_rsel_0        	EQU   $FF50
ymf_data_0        	EQU   $FF51
ymf_rsel_1        	EQU   $FF52
ymf_data_1        	EQU   $FF53
ymf_reset         	EQU   $FF54

mmmpi_extended_reg	EQU 	$FF42

; CoCoPSG Definitions and Equates
psg_mem_bank_0 		EQU 	$FF5A
psg_mem_bank_1  		EQU 	$FF5B
psg_control_reg 		EQU 	$FF5D
psg_ym_reg_select 	EQU 	$FF5E
psg_ym_data_port 		EQU 	$FF5F

; Game Master Cartridge Definitions and Equates
gmc_register 		EQU  	$FF41

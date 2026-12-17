; /cctq lets IOMan own the clock and queue for the lifetime of the path.
; This SCF descriptor travels with the driver in the cctsound file.
H6309 equ 1
      include os9.d
      mod End,Name,Devic+Objct,ReEnt,Manager,Driver
      fcb UPDAT.+SHARE.,$07
      fdb $FF00
      fcb 1,DT.SCF
Manager fcs "SCF"
Driver  fcs "CCTSound"
Name    fcs "cctq"
      fcb 1
      emod
End   equ *

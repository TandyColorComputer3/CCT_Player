* Independent process progress probe for isolated MAME tests.
* User state, private U data. No display, file, device or shared-memory I/O.
* Each iteration increments a private 16-bit counter, then F$Sleep(61) asks
* EOU for 60 ticks. X input to F$Sleep, D/X/CC scratch. Sleep errors return
* via F$Exit; there is no interrupt masking. Host may observe the Tick code
* address only after validating this module's name/size/CRC and task mapping.
H6309   equ 1
        include os9.d
        mod End,Name,Prgrm+Objct,ReEnt,Start,MemSize
        org 0
Count   rmb 2
MemSize equ .
Name    fcs 'silentprog'
        fcb 1
Start   clr Count,u
        clr Count+1,u
Tick    ldd Count,u
        addd #1
        std Count,u
        ldx #61
        os9 F$Sleep
        bcc Tick
        os9 F$Exit
        emod
End     equ *

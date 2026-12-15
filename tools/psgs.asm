; Exclusive SCF descriptor for the opt-in streaming IRQ experiment.
H6309 equ 1
        include os9.d
        mod End,Name,Devic+Objct,ReEnt,Manager,Driver
        fcb UPDAT.+SHARE.,$07
        fdb $FF00
        fcb 1,DT.SCF
Manager fcs "SCF"
        ifdef OPL_DRIVER
        ifdef OPL_OPEN_PROBE
        ifdef OPL_TINY_PROBE
        ifdef OPL_PROBE_6
Driver  fcs "OPLPrb6"
Name    fcs "opx6"
        else
        ifdef OPL_PROBE_5
Driver  fcs "OPLPrb5"
Name    fcs "opx5"
        else
        ifdef OPL_PROBE_4
Driver  fcs "OPLPrb4"
Name    fcs "opx4"
        else
Driver  fcs "OPLPrbTiny"
Name    fcs "opxt"
        endc
        endc
        endc
        else
Driver  fcs "OPLProbe"
Name    fcs "opxp"
        endc
        else
        ifdef OPL_PAGED
Driver  fcs "OPLPages"
Name    fcs "oplp"
        else
Driver  fcs "OPLStream"
Name    fcs "opls"
        endc
        endc
        else
        ifdef GMC_DRIVER
Driver  fcs "GMCStream"
Name    fcs "gmcs"
        else
Driver  fcs "PSGStream"
Name    fcs "psgs"
        endc
        endc
        fcb 1
        emod
End     equ *

* Standalone Phase 9 experimental bus primitive. D=register/value, U=driver
* static; preserves CC, D and MPI state. Called only with existing exclusive
* OPL ownership. Each bank writes select then data; $FF7F slot selection is
* restored before return. IRQ/FIRQ are masked only across each transaction.
* Base has two LBRNs after select and after data. Define OPL_PACING_EXTRA=1
* for two additional LBRNs at each gap; nonzero costs are experimental and
* require cycle and physical bus remeasurement. Never shorten the base gap.
        ifndef OPL_PACING_EXTRA
OPL_PACING_EXTRA equ 0
        endc
Bank0   pshs cc,d
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$f0
        ora #4
        sta >$ff7f
        lda 2,s
        sta >$ff50
        lbrn Bank0
        lbrn Bank0
        ifne OPL_PACING_EXTRA
        lbrn Bank0
        lbrn Bank0
        endc
        ldb 3,s
        stb >$ff51
        bra Gap
BankOne pshs cc,d
        orcc #$50
        lda >$ff7f
        pshs a
        anda #$f0
        ora #4
        sta >$ff7f
        lda 2,s
        sta >$ff52
        lbrn BankOne
        lbrn BankOne
        ifne OPL_PACING_EXTRA
        lbrn BankOne
        lbrn BankOne
        endc
        ldb 3,s
        stb >$ff53
Gap     lbrn Gap
        lbrn Gap
        ifne OPL_PACING_EXTRA
        lbrn Gap
        lbrn Gap
        endc
        puls a
        sta >$ff7f
        puls cc,d,pc

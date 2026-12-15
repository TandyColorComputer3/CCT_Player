// Host-only 6809 instruction test of the OS-9 module with synthetic devices.
// Uses the locally installed CMOC usim core; this is not Mega Mini emulation.
#include "mc6809.h"
#include <cassert>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>

class Probe : public mc6809 {
    unsigned char selector=3, mask, feature, initial_feature, initial_cc=0x00;
    int status_reads=0, timer_reads=0, enabled_writes=0, restore_writes=0;
    bool done=false, fail_write=false;
    std::string output;
public:
    Probe(unsigned char m, unsigned char f, bool fail=false)
      : mask(m),feature(f),initial_feature(f),fail_write(fail) {}
    Byte read(Word addr) override {
        if (addr==0xff7f) return selector;
        if (addr==0xff40) return mask;
        if (addr==0xff42) return feature;
        if (addr==0xff41) { ++status_reads; return feature&0x40 ? 0xa5 : 0x5a; }
        if (addr==0xff43 || addr==0xff44) {
            ++timer_reads;
            return addr==0xff43 ? (feature&0x40 ? 0x12 : 0x56) : 0x34;
        }
        assert(addr!=0xff45);
        return mc6809::read(addr);
    }
    void write(Word addr, Byte val) override {
        if (addr==0xff7f) { selector=val; return; }
        if (addr>=0xff40 && addr<=0xff45) {
            assert(addr==0xff42 && (cc.all&0x50)==0x50);
            if (val==(initial_feature|0x40)) ++enabled_writes;
            else { assert(val==initial_feature); ++restore_writes; }
            feature=val; return;
        }
        mc6809::write(addr,val);
    }
    void run_case(const std::vector<unsigned char>& mod, bool expect_abort) {
        const unsigned base=0x2000;
        std::memcpy(memory+base,mod.data(),mod.size());
        pc=base+(mod[9]*256+mod[10]); u=0x4000; s=0x7000; cc.all=initial_cc;
        for (unsigned step=0; step<10000 && !done; ++step) {
            if (memory[pc]==0x10 && memory[pc+1]==0x3f) {
                unsigned call=memory[pc+2]; pc+=3;
                assert(selector==3 && feature==initial_feature);
                assert((cc.all&0x50)==(initial_cc&0x50));
                if (call==0x8c) {
                    for(unsigned i=0;i<y;i++) output.push_back(memory[x+i]);
                    cc.bit.c=fail_write;
                    if (fail_write) b=0xd6;
                } else if (call==0x06) done=true;
                else assert(!"unexpected OS-9 call");
            } else execute();
        }
        assert(done && selector==3 && feature==initial_feature);
        if (expect_abort) {
            assert(status_reads==0 && timer_reads==0);
            assert(enabled_writes==0 && restore_writes==0);
            assert(output=="ABORT: MASK OR TIMER/IRQ ENABLED\r");
        } else {
            assert(status_reads==3 && timer_reads==6);
            assert(enabled_writes==1 && restore_writes==1);
            assert(output=="OFF=5A/5634 ON1=A5/1234 ON2=A5/1234\r");
        }
    }
};
int main(int argc,char **argv) {
    assert(argc==2);
    std::ifstream f(argv[1],std::ios::binary);
    std::vector<unsigned char> mod((std::istreambuf_iterator<char>(f)),{});
    assert(mod.size()>=16 && mod[0]==0x87 && mod[1]==0xcd);
    for (unsigned feature=0;feature<64;++feature)
        Probe(0,feature).run_case(mod,false);
    for (unsigned bit=0;bit<8;++bit)
        Probe(1u<<bit,0).run_case(mod,true);
    Probe(0,0x40).run_case(mod,true);
    Probe(0,0x80).run_case(mod,true);
    Probe(0,0xc0).run_case(mod,true);
    Probe(0,0,true).run_case(mod,false);
    std::puts("PASS: 64 preserved feature values, 11 refusal cases, output-error cleanup");
}

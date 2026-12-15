// Instruction-level test with synthetic board behavior, not a timer model.
// Link with the locally installed CMOC usim 6809 core; see Phase 13 notes.
#include "mc6809.h"
#include <cassert>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

class Test : public mc6809 {
    Byte select=0x23, mask, feat, init_feat, hi=0x56, lo=0x78;
    int board_reads=0, timer_writes=0, enables=0, restores=0, lines=0;
    bool done=false, fail_output;
    std::string output;
public:
    Test(Byte m,Byte f,bool fail=false):mask(m),feat(f),init_feat(f),fail_output(fail) {}
    Byte read(Word addr) override {
        if(addr==0xff7f) return select;
        if(addr>=0xff40 && addr<=0xff45) {
            assert((select&15)==15 && (cc.all&0x50)==0x50);
            ++board_reads;
            if(addr==0xff40) return mask;
            if(addr==0xff42) return feat;
            if(addr==0xff41) return (feat&0x40)?0xa5:0x5a;
            if(addr==0xff43) return hi;
            if(addr==0xff44) return lo;
            assert(!"reset register read");
        }
        return mc6809::read(addr);
    }
    void write(Word addr,Byte val) override {
        if(addr==0xff7f) { assert((cc.all&0x50)==0x50); select=val; return; }
        if(addr>=0xff40 && addr<=0xff45) {
            assert((select&15)==15 && (cc.all&0x50)==0x50);
            if(addr==0xff43) { assert(!(feat&0x40) && !(timer_writes&1)); hi=val; ++timer_writes; return; }
            if(addr==0xff44) { assert(!(feat&0x40) && (timer_writes&1)); lo=val; ++timer_writes; return; }
            if(addr==0xff42) {
                if(val==(init_feat|0x40)) { assert((timer_writes&1)==0); ++enables; }
                else { assert(val==init_feat); ++restores; }
                feat=val; return;
            }
            assert(!"unexpected board write");
        }
        mc6809::write(addr,val);
    }
    void run(const std::vector<Byte>& module,bool abort) {
        constexpr unsigned base=0x2000;
        std::memcpy(memory+base,module.data(),module.size());
        pc=base+module[9]*256+module[10]; u=0x4000; s=0x7000; cc.all=0;
        for(unsigned steps=0;steps<20000&&!done;++steps) {
            if(memory[pc]==0x10 && memory[pc+1]==0x3f) {
                unsigned call=memory[pc+2];pc+=3;
                assert(select==0x23 && feat==init_feat && (cc.all&0x50)==0);
                if(call==0x8c) {
                    for(unsigned i=0;i<y;++i) output.push_back(memory[x+i]);
                    ++lines; cc.bit.c=fail_output;
                    if(fail_output) b=0xd6;
                } else if(call==0x06) done=true;
                else assert(!"unexpected OS-9 call");
            } else execute();
        }
        assert(done && select==0x23 && feat==init_feat);
        if(abort) {
            assert(board_reads==2 && timer_writes==0 && enables==0 && restores==0);
            assert(output=="ABORT: MASK OR TIMER/IRQ ENABLED\r");
        } else {
            const std::string first="SET=0100 PRE=5A/5678 LOAD=5A/0100 ON1=A5/0100 ON2=A5/0100 HIT=A5\r";
            const std::string second="SET=1000 PRE=5A/0100 LOAD=5A/1000 ON1=A5/1000 ON2=A5/1000 HIT=A5\r";
            const std::string third="SET=FFFF PRE=5A/1000 LOAD=5A/FFFF ON1=A5/FFFF ON2=A5/FFFF HIT=A5\r";
            assert(output==(fail_output?first:first+second+third));
            assert(lines==(fail_output?1:3));
            assert(timer_writes==(fail_output?2:6));
            assert(enables==(fail_output?1:3) && restores==enables);
        }
    }
};
int main(int argc,char**argv) {
    assert(argc==2);
    std::ifstream f(argv[1],std::ios::binary);
    std::vector<Byte> mod((std::istreambuf_iterator<char>(f)),{});
    assert(mod.size()>=16 && mod[0]==0x87 && mod[1]==0xcd);
    for(unsigned feature=0;feature<64;++feature) Test(0,feature).run(mod,false);
    for(unsigned bit=0;bit<8;++bit) Test(1u<<bit,0).run(mod,true);
    Test(0,0x40).run(mod,true); Test(0,0x80).run(mod,true); Test(0,0xc0).run(mod,true);
    Test(0,0,true).run(mod,false);
    std::puts("PASS: 64 feature values; 11 guard cases; 3 ordered loads; output failure cleanup");
}

// Host-only deterministic native-rate YMF262 PCM comparison using MAME's
// bundled ymfm implementation. Input event format is documented in the Python
// runner. No live audio, disk images, timer IRQ simulation or physical device.
#include <algorithm>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <vector>
#include "ymfm_opl.h"
struct Event { uint64_t sample; uint8_t bank, reg, value; };
struct Track { uint32_t clock; uint64_t total; std::vector<Event> events; };
static uint64_t integer(std::ifstream &f,int n) {
 uint64_t v=0; for(int i=0;i<n;i++){int c=f.get();if(c==EOF)throw std::runtime_error("truncated");v|=uint64_t(uint8_t(c))<<(8*i);}return v;
}
static Track read(const char *path) {
 std::ifstream f(path,std::ios::binary);char magic[4];f.read(magic,4);
 if(!f || std::string(magic,4)!="EVT1")throw std::runtime_error("bad header");
 Track t;t.clock=integer(f,4);t.total=integer(f,8);auto n=integer(f,8);
 if(n>100000000)throw std::runtime_error("event count");
 t.events.reserve(n);
 for(uint64_t i=0;i<n;i++){
  Event e{integer(f,8),uint8_t(integer(f,1)),uint8_t(integer(f,1)),uint8_t(integer(f,1))};
  if(e.bank>1 || e.sample>t.total || (i&&e.sample<t.events.back().sample))throw std::runtime_error("bad event");
  t.events.push_back(e);
 }
 if(f.get()!=EOF)throw std::runtime_error("trailing bytes");return t;
}
class Chip : public ymfm::ymfm_interface {
public:
 ymfm::ymf262 chip;
 Chip():chip(*this){chip.reset();}
 void write(Event const &e){chip.write(e.bank?2:0,e.reg);chip.write(e.bank?3:1,e.value);}
};
int main(int argc,char **argv){
 try{
  if(argc!=3)throw std::runtime_error("usage: compare source.evt reconstructed.evt");
  Track a=read(argv[1]),b=read(argv[2]);if(a.clock!=b.clock||a.total!=b.total)throw std::runtime_error("clock/duration mismatch");
  Chip x,y;const uint64_t rate=x.chip.sample_rate(a.clock);const uint64_t frames=a.total*rate/44100;
  uint64_t ia=0,ib=0,different=0,rawdiff=0,peak=0,nonzero=0,sourcepeak=0,hash=1469598103934665603ULL;
  for(uint64_t frame=0;frame<frames;frame++){
   while(ia<a.events.size() && a.events[ia].sample*rate<=frame*44100)x.write(a.events[ia++]);
   while(ib<b.events.size() && b.events[ib].sample*rate<=frame*44100)y.write(b.events[ib++]);
   ymfm::ymf262::output_data xa{},yb{};x.chip.generate(&xa);y.chip.generate(&yb);
   for(int j=0;j<4;j++)if(xa.data[j]!=yb.data[j])rawdiff++;
   int64_t l1=int64_t(xa.data[0])+xa.data[2],r1=int64_t(xa.data[1])+xa.data[3];
   int64_t l2=int64_t(yb.data[0])+yb.data[2],r2=int64_t(yb.data[1])+yb.data[3];
   uint64_t dl=uint64_t(l1>l2?l1-l2:l2-l1),dr=uint64_t(r1>r2?r1-r2:r2-r1);
   peak=std::max(peak,std::max(dl,dr));if(dl||dr)different++;
   if(l1||r1)nonzero++;
   sourcepeak=std::max(sourcepeak,std::max(uint64_t(l1<0?-l1:l1),uint64_t(r1<0?-r1:r1)));
   hash=(hash^uint32_t(l1))*1099511628211ULL;hash=(hash^uint32_t(r1))*1099511628211ULL;
  }
  // Events at exactly terminal sample still count for register ordering even
  // though no subsequent PCM frame exists.
  while(ia<a.events.size())x.write(a.events[ia++]);while(ib<b.events.size())y.write(b.events[ib++]);
  std::cout<<"{\"rate\":"<<rate<<",\"frames\":"<<frames<<",\"stereo_different_frames\":"<<different
           <<",\"raw_bus_differences\":"<<rawdiff<<",\"peak_abs_difference\":"<<peak
           <<",\"nonzero_stereo_frames\":"<<nonzero<<",\"source_peak\":"<<sourcepeak<<",\"source_pcm_fnv64\":\""<<std::hex<<hash<<"\"}"<<std::endl;
  return different||rawdiff?1:0;
 }catch(std::exception const &e){std::cerr<<e.what()<<std::endl;return 2;}
}

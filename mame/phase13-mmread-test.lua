-- Private EOU disk; verifies mmread's actual module before read-only taps.
local m=manager.machine;local cpu=m.devices[':maincpu'];local mem=cpu.spaces.program
local out=assert(os.getenv('PHASE13_MMREAD_DIR'));local f=assert(io.open(out..'/bus.csv','w'))
f:write('cycle,kind,address,value,pc,cc,pid\n')
local function item(d,k)return emu.item(assert(d.items['0/'..k])) end
local ram=item(m.devices[':ram'],'m_pointer');local mmu=item(m.devices[':gime'],'m_mmu');local regs=item(m.devices[':gime'],'m_gime_registers')
local function sb(a)return ram:read(mmu:read(a//8192)*8192+a%8192) end
local function sw(a)return sb(a)*256+sb(a+1) end
local function record(kind,a,d)
 if (regs:read(1)&1)~=1 then return end
 local pd=sw(0x50);if pd<0x200 or pd>=0xfe00 then return end
 local pid=sb(pd);local base=sw(pd+17)
 local function pb(pos)local b=sw(pd+64+2*(pos//8192));return b<256 and ram:read(b*8192+pos%8192) or 0 end
 if base<0x2000 or pb(base)~=0x87 or pb(base+1)~=0xcd or pb(base+2)*256+pb(base+3)~=162 or pb(base+159)~=0xe5 or pb(base+160)~=0xd1 or pb(base+161)~=0xfb then return end
 f:write(string.format('%d,%s,%04x,%02x,%04x,%02x,%d\n',cpu.phase4_total_cycles,kind,a,d,cpu.state.PC.value,cpu.state.CC.value,pid))
end
local taps={}
local boot,run,done,attached=false,false,false,false
emu.register_frame_done(function()
 local t=m.time:as_double()
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not attached and t>=40 then
  attached=true
  taps[#taps+1]=mem:install_read_tap(0xff40,0xff45,'mmread-board',function(a,d)record('read',a,d)end)
  taps[#taps+1]=mem:install_read_tap(0xff7f,0xff7f,'mmread-select-read',function(a,d)record('read',a,d)end)
  taps[#taps+1]=mem:install_write_tap(0xff7f,0xff7f,'mmread-select-write',function(a,d)record('write',a,d)end)
 end
 if not run and t>=45 then run=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('/d1/mmread{ENTER}') end
 if not done and t>=75 then done=true;m.screens[':screen']:snapshot(out..'/mmread.png');f:close();print('MMREAD SCREEN CAPTURED');m:exit() end
end)

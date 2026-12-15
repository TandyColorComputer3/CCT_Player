-- Host-only cycle taps for the isolated synthetic block-copy transport probe.
-- Requires the Phase 4 read-only CPU counter and matching module identities.
local m=manager.machine
local cpu=m.devices[':maincpu'];assert(cpu.phase4_total_cycles)
local mem=cpu.spaces.program
local function item(dev,key) return emu.item(assert(dev.items['0/'..key])) end
local mmu=item(m.devices[':gime'],'m_mmu')
local regs=item(m.devices[':gime'],'m_gime_registers')
local ram=item(m.devices[':ram'],'m_pointer')
local function sb(a) return ram:read(mmu:read(a//8192)*8192+a%8192) end
local function sw(a) return sb(a)*256+sb(a+1) end
local dir=assert(os.getenv('PHASE6_BLOCK_DIR'))
local dsize=tonumber(os.getenv('PHASE6_DRIVER_SIZE') or '255')
local dcrc=os.getenv('PHASE6_DRIVER_CRC') or 'bb2fd7'
local psize=tonumber(os.getenv('PHASE6_PROBE_SIZE') or '163')
local pcrc=os.getenv('PHASE6_PROBE_CRC') or 'dac3de'
local setoff=tonumber(os.getenv('PHASE6_SET_OFFSET') or '71')
local movecall=tonumber(os.getenv('PHASE6_MOVE_CALL') or '198')
local movereturn=tonumber(os.getenv('PHASE6_MOVE_RETURN') or '201')
local passoff=tonumber(os.getenv('PHASE6_PASS_OFFSET') or '127')
local failoff=tonumber(os.getenv('PHASE6_FAIL_OFFSET') or '155')
local f=assert(io.open(dir..'/cycles.csv','w'))
f:write('cycle,kind,pc,pid,x,y,cc\n')
local taps={};local driver=false;local program=false;local done=nil
local function emit(kind,addr)
 local ptr=sw(0x50);local pid=ptr==0 and 0 or sb(ptr)
 f:write(string.format('%d,%s,%04x,%d,%d,%d,%02x\n',cpu.phase4_total_cycles,kind,addr,pid,cpu.state.X.value,cpu.state.Y.value,cpu.state.CC.value))
end
local function hook(addr,kind,task,pid)
 taps[#taps+1]=mem:install_read_tap(addr,addr,'phase6-'..kind,function(a,data)
  if (task==nil or (regs:read(1)&1)==task) and cpu.state.PC.value==a+1 then
   local current=sb(sw(0x50))
   if pid and current~=pid then return end
   emit(kind,a)
   if kind=='passed' or kind=='failed' then done=kind end
  end
 end)
end
local function attach_driver()
 if driver or not program then return end
 for base=0,0xfe00-dsize do
  if sb(base)==0x87 and sb(base+1)==0xcd and sw(base+2)==dsize and string.format('%02x%02x%02x',sb(base+dsize-3),sb(base+dsize-2),sb(base+dsize-1))==dcrc then
   print(string.format('DRIVER base=%04x crc=%s',base,dcrc))
   hook(base+setoff,'setstat',nil);hook(base+movecall,'move-call',nil);hook(base+movereturn,'move-return',nil)
   if sb(0xf000)==0x87 and sb(0xf001)==0xcd and sw(0xf002)==3805 and sb(0xf000+3802)==0x9d and sb(0xf000+3803)==0x89 and sb(0xf000+3804)==0xbe and sb(0xfbbe)==0x1a and sb(0xfbca)==0x1c then
    print('KERNEL f000 crc=9d89be: installing FMove mask taps')
    hook(0xfbbe,'mask-start',0);hook(0xfbca,'mask-end',0)
   else print('KERNEL NOT MATCHED: mask timing unavailable') end
   driver=true;return
  end
 end
end
local function attach_program()
 if program then return end
 local tablebase=sw(0x48)
 for pid=1,63 do
  local desc=sb(tablebase+pid)*256
  if desc~=0 and sb(desc)==pid then
   local base=sw(desc+17)
   local function pb(a) local b=sw(desc+64+2*(a//8192));return b<256 and ram:read(b*8192+a%8192) or 0 end
   if base>=0x2000 and pb(base)==0x87 and pb(base+1)==0xcd and pb(base+2)*256+pb(base+3)==psize and string.format('%02x%02x%02x',pb(base+psize-3),pb(base+psize-2),pb(base+psize-1))==pcrc then
    print(string.format('PROGRAM pid=%d base=%04x crc=%s',pid,base,pcrc))
    hook(base+0x44,'user-call',1,pid);hook(base+0x47,'user-return',1,pid)
    hook(base+passoff,'passed',1,pid);hook(base+failoff,'failed',1,pid)
    program=true;return
   end
  end
 end
end
local boot,load,run=false,false,false
emu.register_frame_done(function()
 local t=m.time:as_double()
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not load and t>=35 then load=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('load /d1/bcpkg{ENTER}') end
 if not run and t>=55 then run=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('/d1/blockprobe{ENTER}') end
 attach_program();attach_driver()
 if done then print('PROBE '..done);m.screens[':screen']:snapshot(dir..'/result.png');f:close();m:exit() end
 if t>=125 then print('PROBE TIMEOUT');m.screens[':screen']:snapshot(dir..'/timeout.png');f:close();m:exit() end
end)

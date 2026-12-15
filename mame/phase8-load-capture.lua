-- Host-only taps for the isolated synthetic rolling-block queue.
-- Exact module CRC/size/offsets below match scripts/build-phase7.sh output.
local m=manager.machine
local cpu=m.devices[':maincpu'];assert(cpu.phase7_total_cycles or cpu.phase4_total_cycles)
local mem=cpu.spaces.program
local function item(dev,key) return emu.item(assert(dev.items['0/'..key])) end
local mmu=item(m.devices[':gime'],'m_mmu')
local regs=item(m.devices[':gime'],'m_gime_registers')
local ram=item(m.devices[':ram'],'m_pointer')
local function sb(a) return ram:read(mmu:read(a//8192)*8192+a%8192) end
local function sw(a) return sb(a)*256+sb(a+1) end
local function cycles() return cpu.phase4_total_cycles end
local dir=assert(os.getenv('PHASE8_LOAD_DIR'))
local f=assert(io.open(dir..'/events.csv','w'))
f:write('cycle,kind,pc,pid,u,x,y,cc,count,head,tail,consumed,errors,block\n')
local taps={};local driver=false;local program=false;local done=nil
local datau=nil;local copying=false;local inside=false
local function emit(kind,addr,slot)
 local ptr=sw(0x50);local pid=ptr==0 and 0 or sb(ptr)
 local n,h,t,c,e='','','','',''
 if datau and not copying then n=sb(datau+0x3d);h=sb(datau+0x3e);t=sb(datau+0x3f);c=sw(datau+0x2e);e=sw(datau+0x30) end
 local block=''
 if slot then for i=0,18 do block=block..string.format('%02x',sb(slot+i)) end end
 f:write(string.format('%d,%s,%04x,%d,%04x,%d,%d,%02x,%s,%s,%s,%s,%s,%s\n',cycles(),kind,addr,pid,cpu.state.U.value,cpu.state.X.value,cpu.state.Y.value,cpu.state.CC.value,tostring(n),tostring(h),tostring(t),tostring(c),tostring(e),block))
end
local function hook(addr,kind,task,pid)
 taps[#taps+1]=mem:install_read_tap(addr,addr,'phase7-'..kind,function(a,data)
  if (task==nil or (regs:read(1)&1)==task) and cpu.state.PC.value==a+1 then
   local cur=sb(sw(0x50));if pid and cur~=pid then return end
   if kind=='irq' then inside=true end
   if kind=='copy-call' then datau=sw(cpu.state.S.value);copying=true end
   if kind=='copy-return' then copying=false end
   if (kind=='mask-start' or kind=='mask-end') and not copying then return end
   if kind=='consume' then emit(kind,a,cpu.state.X.value) else emit(kind,a) end
   if kind=='irq-exit' then inside=false end
   if kind=='passed' or kind=='failed' then done=kind end
  end
 end)
end
local function attach_program()
 if program then return end
 local tablebase=sw(0x48)
 for pid=1,63 do
  local desc=sb(tablebase+pid)*256
  if desc~=0 and sb(desc)==pid then
   local base=sw(desc+17)
   local function pb(a) local b=sw(desc+64+2*(a//8192));return b<256 and ram:read(b*8192+a%8192) or 0 end
   if base>=0x2000 and pb(base)==0x87 and pb(base+1)==0xcd and pb(base+2)*256+pb(base+3)==98 and pb(base+95)==0xbf and pb(base+96)==0xbf and pb(base+97)==0x31 then
    print(string.format('PROGRAM pid=%d base=%04x crc=bfbf31',pid,base))
    hook(base+0x51,'passed',1,pid);hook(base+0x5a,'failed',1,pid)
    program=true;return
   end
  end
 end
end
local function attach_driver()
 if driver or not program then return end
 for base=0,0xfe00-390 do
  if sb(base)==0x87 and sb(base+1)==0xcd and sw(base+2)==390 and sb(base+387)==0x7d and sb(base+388)==0x35 and sb(base+389)==0x93 then
   print(string.format('DRIVER base=%04x crc=7d3593',base))
   hook(base+0xfb,'irq',0);hook(base+0x12c,'irq-exit',0)
   hook(base+0x12e,'bank0',0);hook(base+0x152,'bank1',0)
   hook(base+0x108,'decode',0);hook(base+0x11c,'write-return',0)
   taps[#taps+1]=mem:install_write_tap(0xff50,0xff53,'phase8-bus',function(a,d)
    if inside then emit(string.format('port-%04x-%02x',a,d),a) end
   end)
   taps[#taps+1]=mem:install_write_tap(0xff7f,0xff7f,'phase8-mpi',function(a,d)
    if inside then emit(string.format('mpi-%02x',d),a) end
   end)
   driver=true;return
  end
 end
end
local boot,load,run,gshell=false,false,false,false
local benchstart=nil
emu.register_frame_done(function()
 local t=m.time:as_double()
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not load and t>=35 then load=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('load /d1/obpkg{ENTER}') end
 if not run and t>=55 then run=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('/d1/obtest &{ENTER}') end
 attach_program();attach_driver()
 if program and not benchstart then benchstart=t end
 if benchstart and not gshell and t>=benchstart+2 then gshell=true; print("GSHELL COMMAND POSTED");m.natkeyboard.in_use=true;m.natkeyboard:post_coded("gshell{ENTER}") end
 if done then print('PROBE '..done);m.screens[':screen']:snapshot(dir..'/result.png');f:close();m:exit() end
 if t>=125 then print('PROBE TIMEOUT');m.screens[':screen']:snapshot(dir..'/timeout.png');f:close();m:exit() end
end)

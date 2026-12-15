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
local dir=assert(os.getenv('PHASE9_GUARD_DIR'))
local f=assert(io.open(dir..'/events.csv','w'))
f:write('cycle,kind,pc,pid,u,x,y,cc,count,head,tail,consumed,errors,block,canary\n')
local taps={};local driver=false;local program=false;local done=nil
local datau=nil;local copying=false;local inside=false
local function emit(kind,addr,slot)
 local ptr=sw(0x50);local pid=ptr==0 and 0 or sb(ptr)
 local n,h,t,c,e='','','','',''
 if datau and not copying then n=sb(datau+0x3d);h=sb(datau+0x3e);t=sb(datau+0x3f);c=sw(datau+0x2e);e=sw(datau+0x30) end
 local guard=''
 if datau and not copying then for i=0,7 do guard=guard..string.format('%02x',sb(datau+0x43+i)) end;for i=0,7 do guard=guard..string.format('%02x',sb(datau+0x14b+i)) end end
 local block=''
 if slot then for i=0,18 do block=block..string.format('%02x',sb(slot+i)) end end
 f:write(string.format('%d,%s,%04x,%d,%04x,%d,%d,%02x,%s,%s,%s,%s,%s,%s,%s\n',cycles(),kind,addr,pid,cpu.state.U.value,cpu.state.X.value,cpu.state.Y.value,cpu.state.CC.value,tostring(n),tostring(h),tostring(t),tostring(c),tostring(e),block,guard))
end
local function hook(addr,kind,task,pid)
 taps[#taps+1]=mem:install_read_tap(addr,addr,'phase7-'..kind,function(a,data)
  if (task==nil or (regs:read(1)&1)==task) and cpu.state.PC.value==a+1 then
   local cur=sb(sw(0x50));if pid and cur~=pid then return end
   if kind=='irq' then datau=cpu.state.U.value;inside=true end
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
   if base>=0x2000 and pb(base)==0x87 and pb(base+1)==0xcd and pb(base+2)*256+pb(base+3)==651 and pb(base+648)==0x36 and pb(base+649)==0x54 and pb(base+650)==0x13 then
    print(string.format('PROGRAM pid=%d base=%04x crc=365413',pid,base))
    hook(base+0x238,'submit-call',1,pid);hook(base+0x23b,'submit-return',1,pid)
    hook(base+0x230,'passed',1,pid);hook(base+0x283,'failed',1,pid)
    program=true;return
   end
  end
 end
end
local function attach_driver()
 if driver or not program then return end
 for base=0,0xfe00-826 do
  if sb(base)==0x87 and sb(base+1)==0xcd and sw(base+2)==826 and sb(base+823)==0xd0 and sb(base+824)==0x1c and sb(base+825)==0x60 then
   print(string.format('DRIVER base=%04x crc=d01c60',base))
   hook(base+0x178,'copy-call',0);hook(base+0x17b,'copy-return',0)
   hook(base+0x1b3,'publish-begin',0);hook(base+0x1c5,'publish-end',0)
   hook(base+0x1b7,'publish-masked',0);hook(base+0x1c7,'publish-restored',0)
   hook(base+0x2e8,'irq',0);hook(base+0x335,'irq-exit',0)
   hook(base+0x304,'consume',0);hook(base+0x294,'cancel',0)
   if sb(0xf000)==0x87 and sb(0xf001)==0xcd and sw(0xf002)==3805 and sb(0xf000+3802)==0x9d and sb(0xf000+3803)==0x89 and sb(0xf000+3804)==0xbe and sb(0xfbbe)==0x1a and sb(0xfbca)==0x1c then
    print('KERNEL f000 crc=9d89be matched');hook(0xfbbe,'mask-start',0);hook(0xfbca,'mask-end',0)
   else print('KERNEL NOT MATCHED') end
   driver=true;return
  end
 end
end
local boot,load,run=false,false,false
emu.register_frame_done(function()
 local t=m.time:as_double()
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not load and t>=35 then load=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('load /d1/rollpkg{ENTER}') end
 if not run and t>=55 then run=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('/d1/rolltest{ENTER}') end
 attach_program();attach_driver()
 if done then print('PROBE '..done);m.screens[':screen']:snapshot(dir..'/result.png');f:close();m:exit() end
 if t>=125 then print('PROBE TIMEOUT');m.screens[':screen']:snapshot(dir..'/timeout.png');f:close();m:exit() end
end)

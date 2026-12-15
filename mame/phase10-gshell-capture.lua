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
local dir=assert(os.getenv('PHASE10_GUI_DIR'))
local f=assert(io.open(dir..'/events.csv','w'))
local timerlog=assert(io.open(dir..'/timer-state.csv','w'));timerlog:write('seconds,hw90,hw91,hw92,hw93,hw94,hw95,shadow90,shadow91,shadow92,shadow93,shadow94,shadow95\n');local last_timer_second=-1
local input_dumped=false
f:write('cycle,kind,pc,pid,u,x,y,cc,count,head,tail,consumed,errors,block\n')
local taps={};local driver=false;local program=false;local done=nil
local datau=nil;local copying=false;local inside=false
local in_vector=false;local audio_seen=false;local await_resume=false;local rti_pc=0
local first_write_time=nil;local midshot=false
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
   if kind=='irq' then inside=true;audio_seen=true end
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
   if base>=0x2000 and pb(base)==0x87 and pb(base+1)==0xcd and pb(base+2)*256+pb(base+3)==108 and pb(base+105)==0xc4 and pb(base+106)==0x39 and pb(base+107)==0xe4 then
    print(string.format('PROGRAM pid=%d base=%04x crc=c439e4',pid,base))
    hook(base+0x5b,'passed',1,pid);hook(base+0x64,'failed',1,pid)
    program=true;return
   end
  end
 end
end
local function attach_driver()
 if driver or not program then return end
 for base=0,0xfe00-5683 do
  if sb(base)==0x87 and sb(base+1)==0xcd and sw(base+2)==5683 and string.format('%02x%02x%02x',sb(base+5680),sb(base+5681),sb(base+5682))==assert(os.getenv('PHASE9_DRIVER_CRC')) then
   print(string.format('DRIVER base=%04x crc=%s',base,assert(os.getenv('PHASE9_DRIVER_CRC'))))
   assert(sb(0xf000)==0x87 and sb(0xf001)==0xcd and sw(0xf002)==3805 and sb(0xf000+3802)==0x9d and sb(0xf000+3803)==0x89 and sb(0xf000+3804)==0xbe,'unexpected KrnP1 module')
   assert(sb(0xfef7)==0x20 and sb(0xfe22)==0x3b and sb(0xfe4f)==0x3b,'unexpected kernel vector/RTI bytes')
   print('KERNEL f000 crc=9d89be matched')
   hook(base+0x104,'irq',0);hook(base+0x169,'irq-exit',0)
   taps[#taps+1]=mem:install_read_tap(0xfef7,0xfef7,'phase9-vector',function(a,d)
    if cpu.state.PC.value==a+1 then in_vector=true;audio_seen=false;emit('cpu-vector',a) end
   end)
   for _,addr in ipairs({0xfe22,0xfe38,0xfe4f,0xfe68}) do
    taps[#taps+1]=mem:install_read_tap(addr,addr,'phase9-rti',function(a,d)
     if in_vector and audio_seen and cpu.state.PC.value==a+1 then
      emit('cpu-rti',a);await_resume=true;rti_pc=a;in_vector=false
     end
    end)
   end
   taps[#taps+1]=mem:install_read_tap(0,0xffff,'phase9-resume',function(a,d)
    if await_resume and a~=rti_pc and cpu.state.PC.value==a+1 then
     await_resume=false;emit('cpu-resume',a)
    end
   end)
   hook(base+0x16b,'bank0',0);hook(base+0x18f,'bank1',0)
   hook(base+0x127,'decode',0);hook(base+0x146,'write-return',0)
   taps[#taps+1]=mem:install_write_tap(0xff50,0xff53,'phase8-bus',function(a,d)
    if inside then if not first_write_time then first_write_time=m.time:as_double() end;emit(string.format('port-%04x-%02x',a,d),a) end
   end)
   taps[#taps+1]=mem:install_write_tap(0xff7f,0xff7f,'phase8-mpi',function(a,d)
    if inside then emit(string.format('mpi-%02x',d),a) end
   end)
   driver=true;return
  end
 end
end
local silent=false
local function attach_silent()
 if silent then return end
 local tb=sw(0x48)
 for pid=1,63 do
  local desc=sb(tb+pid)*256
  if desc~=0 and sb(desc)==pid then
   local base=sw(desc+17)
   local function pb(a) local b=sw(desc+64+2*(a//8192));return b<256 and ram:read(b*8192+a%8192) or 0 end
   if base>=0x2000 and pb(base)==0x87 and pb(base+1)==0xcd and pb(base+2)*256+pb(base+3)==49 and pb(base+46)==0xe1 and pb(base+47)==0x78 and pb(base+48)==0x42 then
    hook(base+28,'silent-progress',1,pid);silent=true;print('SILENTPROG matched');return
   end
  end
 end
end
local boot,load,run,silentlaunch,gshell=false,false,false,false,false
local benchstart=nil
emu.register_frame_done(function()
 local t=m.time:as_double()
 if first_write_time then
  local elapsed=t-first_write_time
  local jp=m.ioport.ports[':joystick_rx'].fields['AD Stick X']
  local kp=m.ioport.ports[':joystick_ry'].fields['AD Stick Y']
  local bp=m.ioport.ports[':joystick_buttons'].fields['Right Button 1']
  if elapsed>=0.15 and not mouse_move then mouse_move=true;jp:set_value(40);kp:set_value(300);print('GUI moved') end
  if elapsed>=0.45 and not mouse_shot then mouse_shot=true;m.screens[':screen']:snapshot(dir..'/gui-moved.png') end
  if elapsed>=0.60 and not press1 then press1=true;bp:set_value(1);print('GUI press1') end
  if elapsed>=0.73 and not release1 then release1=true;bp:set_value(0) end
  if elapsed>=0.85 and not press2 then press2=true;bp:set_value(1);print('GUI press2') end
  if elapsed>=0.98 and not release2 then release2=true;bp:set_value(0) end
  if elapsed>=1.25 and not mouse_after then mouse_after=true;m.screens[':screen']:snapshot(dir..'/gui-after.png') end
 end
 if t>=40 and not input_dumped then
  input_dumped=true
  for tag,port in pairs(m.ioport.ports) do
   if string.find(tag,'joystick_') or string.find(tag,'ctrl_sel') then
    for name,field in pairs(port.fields) do print(string.format('INPUT %s %s min=%s max=%s',tag,name,tostring(field.minvalue),tostring(field.maxvalue))) end
   end
  end
 end
 if t>=40 and math.floor(t)~=last_timer_second then
  last_timer_second=math.floor(t)
  timerlog:write(string.format('%d,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x\n',last_timer_second,regs:read(0),regs:read(1),regs:read(2),regs:read(3),regs:read(4),regs:read(5),sb(0x90),sb(0x91),sb(0x92),sb(0x93),sb(0x94),sb(0x95)))
 end
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not load and t>=35 then load=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('load /d1/obpkg{ENTER}') end
 if not silentlaunch and t>=50 then silentlaunch=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('/d1/silentprog &{ENTER}') end
 if not run and t>=70 then run=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('/d1/obtest &{ENTER}') end
 if first_write_time and not midshot and t>=first_write_time+0.5 then midshot=true;m.screens[':screen']:snapshot(dir..'/during.png');print('DURING SCREEN CAPTURED') end
 attach_silent();attach_program();attach_driver()
 if program and not benchstart then benchstart=t end
 if benchstart and not gshell and t>=benchstart+1 then gshell=true;print('GSHELL COMMAND POSTED');m.natkeyboard.in_use=true;m.natkeyboard:post_coded('gshell{ENTER}') end
 if done then m.ioport.ports[':joystick_rx'].fields['AD Stick X']:clear_value();m.ioport.ports[':joystick_ry'].fields['AD Stick Y']:clear_value();m.ioport.ports[':joystick_buttons'].fields['Right Button 1']:clear_value();print('PROBE '..done);m.screens[':screen']:snapshot(dir..'/result.png');f:close();timerlog:close();m:exit() end
 if t>=125 then print('PROBE TIMEOUT');m.screens[':screen']:snapshot(dir..'/timeout.png');f:close();timerlog:close();m:exit() end
end)

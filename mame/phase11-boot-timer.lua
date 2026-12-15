-- Phase 11 passive observer. Guest I/O changes consist only of typed DOS,
-- directory listing and GShell commands. No timer writes or status reads.
local m=manager.machine
local cpu=assert(m.devices[':maincpu']);assert(cpu.phase4_total_cycles)
local mem=cpu.spaces.program
local function item(dev,key) return emu.item(assert(dev.items['0/'..key])) end
local gime=assert(m.devices[':gime'])
local regs=item(gime,'m_gime_registers')
local mmu=item(gime,'m_mmu')
local blink=item(gime,'m_is_blinking')
local timer=item(gime,'m_timer_value')
local ram=item(assert(m.devices[':ram']),'m_pointer')
local function sb(a) return ram:read(mmu:read(a//8192)*8192+a%8192) end
local function sw(a) return sb(a)*256+sb(a+1) end
local out=assert(os.getenv('PHASE11_BOOT_DIR'))
local writes=assert(io.open(out..'/writes.csv','w'))
local states=assert(io.open(out..'/states.csv','w'))
local flips=assert(io.open(out..'/blink.csv','w'))
local modules=assert(io.open(out..'/modules.csv','w'))
writes:write('seconds,cycle,address,value,pc_after,task,pid,sys90,sys91,sys92,sys93,sys94,sys95,pc_bytes,mmu_task\n')
states:write('seconds,cycle,hw90,hw91,hw92,hw93,hw94,hw95,shadow90,shadow91,shadow92,shadow93,shadow94,shadow95,timer_value,blink\n')
flips:write('seconds,cycle,blink,timer_value\n')
modules:write('seconds,base,name,size,crc\n')
local bootblock=nil;local bootpc=nil;local dumped=false
local watch={}
local tap_callback=function(a,d)
 -- FF91 bit 0 changes frequently for OS task selection. Log writes only
 -- when its timer-input-select bit 5 changes, not task-only updates.
 if a==0xff91 and ((d ~ regs:read(1)) & 0x20)==0 then return end
 local task=regs:read(1)&1
 local pc=cpu.state.PC.value;local blockmap={}
 for i=0,7 do blockmap[#blockmap+1]=string.format('%02x',mmu:read(task*8+i)) end
 local bytes=''
 for i=6,1,-1 do
  local addr=(pc-i)&0xffff;local block=mmu:read(task*8+addr//8192)
  bytes=bytes..string.format('%02x',ram:read(block*8192+addr%8192))
 end
 if (a==0xff94 or a==0xff95) and m.time:as_double()>5 then
  bootblock=mmu:read(task*8+pc//8192);bootpc=pc
 end
 local ptr=sw(0x50);local pid=0
 if ptr>=0x200 and ptr<0xfe00 then pid=sb(ptr) end
 writes:write(string.format('%.9f,%d,%04x,%02x,%04x,%d,%d,%02x,%02x,%02x,%02x,%02x,%02x,%s,%s\n',m.time:as_double(),cpu.phase4_total_cycles,a,d,pc,task,pid,sb(0x90),sb(0x91),sb(0x92),sb(0x93),sb(0x94),sb(0x95),bytes,table.concat(blockmap,':')))
end
local installed=false
local late=false
local function state(t)
 states:write(string.format('%.6f,%d,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%02x,%d,%d\n',t,cpu.phase4_total_cycles,regs:read(0),regs:read(1),regs:read(2),regs:read(3),regs:read(4),regs:read(5),sb(0x90),sb(0x91),sb(0x92),sb(0x93),sb(0x94),sb(0x95),timer:read(0),blink:read(0)))
end
local function inventory(t)
 local names={krnp2=true,clock=true,clock2=true,vtio=true,cowin=true,covdg=true,joydrv=true}
 for base=0x2000,0xfdff-16 do
  if sb(base)==0x87 and sb(base+1)==0xcd then
   local size=sw(base+2);local off=sw(base+4)
   if size>=16 and base+size<=0xfe00 and off<size then
    local name=''
    for i=0,30 do local c=sb(base+off+i);name=name..string.char(c&127);if c&128~=0 then break end end
    if names[name:lower()] then
     modules:write(string.format('%.3f,%04x,%s,%d,%02x%02x%02x\n',t,base,name,size,sb(base+size-3),sb(base+size-2),sb(base+size-1)))
    end
   end
  end
 end
end
local boot,disk,gshell,inv1,inv2=false,false,false,false,false
local lastsec=-1;local lastblink=nil
emu.register_frame_done(function()
 local t=m.time:as_double()
 if bootblock and not dumped then
  dumped=true
  local bf=assert(io.open(out..'/writer-page.bin','wb'))
  for i=0,8191 do bf:write(string.char(ram:read(bootblock*8192+i))) end
  bf:close();print(string.format('WRITER PAGE block=%02x pc=%04x',bootblock,bootpc))
 end
 if not installed and t>=5 then installed=true;watch[1]=mem:install_write_tap(0xff90,0xff95,'phase11-boot-timer',tap_callback);print('BOOT TAP INSTALLED') end
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not disk and t>=45 then disk=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('dir /d1{ENTER}');print('DISK COMMAND POSTED') end
 if not gshell and t>=65 then gshell=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('gshell{ENTER}');print('GSHELL COMMAND POSTED') end
 if t>=30 and math.floor(t)~=lastsec then lastsec=math.floor(t);state(t) end
 local b=blink:read(0)
 if b~=lastblink then lastblink=b;flips:write(string.format('%.9f,%d,%d,%d\n',t,cpu.phase4_total_cycles,b,timer:read(0))) end
 if not inv1 and t>=8 then inv1=true;inventory(t);m.screens[':screen']:snapshot(out..'/boot.png') end
 if not inv2 and t>=15 then inv2=true;inventory(t);writes:close();states:close();flips:close();modules:close();print('PASSIVE CAPTURE COMPLETE');m:exit() end
end)

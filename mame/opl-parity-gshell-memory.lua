-- Host-side observer for private EOU media; no guest-memory writes.
-- Validates the kernel identity before using its allocator entry/return taps.
local m=manager.machine
local cpu=m.devices[':maincpu'];local mem=cpu.spaces.program
local out=assert(os.getenv('PARITY_CAPTURE_DIR'))
local case=assert(os.getenv('PARITY_CASE'))
local repeatcase=(case=='repeat' or case=='repeat-no-clock')
local withplayer=(case=='player' or case=='player-no-clock' or repeatcase)
local passes=tonumber(os.getenv('PARITY_PASSES') or '2')
assert(passes>=2 and passes<=16 and passes==math.floor(passes))
local pass=1
local stopat=repeatcase and (145+(passes-2)*42) or 105
local function item(d,k) return emu.item(assert(d.items['0/'..k])) end
local ram=item(m.devices[':ram'],'m_pointer')
local mmu=item(m.devices[':gime'],'m_mmu')
local gregs=item(m.devices[':gime'],'m_gime_registers')
local function sb(a) return ram:read(mmu:read(a//8192)*8192+a%8192) end
local function sw(a) return sb(a)*256+sb(a+1) end
local f=assert(io.open(out..'/memory.csv','w'))
f:write('time,phase,free_system_pages,largest_run,free_physical_blocks,gshell_pid\n')
local a=assert(io.open(out..'/alloc.csv','w'))
a:write('time,kind,pid,request_or_b,cc,system_pages,largest_run,physical_blocks\n')
local maps=assert(io.open(out..'/maps.csv','w'))
maps:write('time,phase,system_page_markers,physical_block_markers,system_dat\n')
local bus=assert(io.open(out..'/bus.csv','w'))
bus:write('time,kind,address,value\n')
local function stats()
 local map,lo,hi=sw(0x4e),sw(0x40),sw(0x42)
 if map==0 or lo==0 or hi<lo or hi-lo>256 then return -1,-1,-1,0 end
 local free,run,best=0,0,0
 for i=0x20,0xec do if sb(map+i)==0 then free=free+1;run=run+1;best=math.max(best,run) else run=0 end end
 local physical=0;for i=lo,hi-1 do if sb(i)==0 then physical=physical+1 end end
 local gs=0;local tablebase=sw(0x48)
 for pid=1,63 do
  local d=sb(tablebase+pid)*256
  if d~=0 and sb(d)==pid then
   local function pb(v)local block=sw(d+64+2*(v//8192));return block<256 and ram:read(block*8192+v%8192) or 0 end
   local base=sw(d+17)
   if pb(base)==0x87 and pb(base+1)==0xcd then
    local off=pb(base+4)*256+pb(base+5);local name=''
    for j=0,20 do local c=pb(base+off+j);name=name..string.char(c&127);if (c&128)~=0 then break end end
    if name:lower()=='gshell' then gs=pid end
   end
  end
 end
 return free,best,physical,gs
end
local function mark(phase)
 local x,y,z,g=stats()
 f:write(string.format('%.6f,%s,%d,%d,%d,%d\n',m.time:as_double(),phase,x,y,z,g));f:flush()
 m.screens[':screen']:snapshot(out..'/'..phase..'.png')
 local map,lo,hi=sw(0x4e),sw(0x40),sw(0x42)
 if map~=0 and lo~=0 and hi>=lo and hi-lo<=256 then
  local pages,blocks,dat={},{},{}
  for i=0,255 do pages[#pages+1]=string.format('%02x',sb(map+i)) end
  for i=lo,hi-1 do blocks[#blocks+1]=string.format('%02x',sb(i)) end
  for i=0,7 do dat[#dat+1]=string.format('%02x',mmu:read(i)) end
  maps:write(string.format('%.6f,%s,%s,%s,%s\n',m.time:as_double(),phase,table.concat(pages),table.concat(blocks),table.concat(dat)))
  maps:flush()
 end
end
local taps={};local installed=false
local sel=nil;local latch={};local first=nil
local function install()
 -- Verify actual live KrnP1 module identity and exact hook bytes.
 if sb(0xf000)~=0x87 or sb(0xf001)~=0xcd or sw(0xf002)~=3805 or
   sb(0xf000+3802)~=0x9d or sb(0xf000+3803)~=0x89 or sb(0xf000+3804)~=0xbe or
   sb(0xf82e)~=0xec or sb(0xf87e)~=0x35 then
  print('KERNEL IDENTITY MISMATCH: allocator taps not installed')
 else
  print('KERNEL IDENTITY MATCHED')
  for _,p in ipairs({{0xf82e,'entry'},{0xf87e,'return'}}) do
   taps[#taps+1]=mem:install_read_tap(p[1],p[1],'alloc-'..p[2],function(addr,data)
    if (gregs:read(1)&1)~=0 or cpu.state.PC.value~=addr+1 then return end
    local d=sw(0x50);local pid=d==0 and 0 or sb(d)
    local free,best,phys=stats()
    local value=p[2]=='entry' and sw(cpu.state.U.value+1) or cpu.state.B.value
    a:write(string.format('%.6f,%s,%d,%d,%02x,%d,%d,%d\n',m.time:as_double(),p[2],pid,value,cpu.state.CC.value,free,best,phys))
   end)
  end
 end
 taps[#taps+1]=mem:install_write_tap(0xff7f,0xff7f,'selector',function(addr,v)
  sel=v;bus:write(string.format('%.9f,mpi,%04x,%02x\n',m.time:as_double(),addr,v))
 end)
 taps[#taps+1]=mem:install_write_tap(0xff50,0xff53,'opl',function(addr,v)
  bus:write(string.format('%.9f,write,%04x,%02x\n',m.time:as_double(),addr,v))
  if sel and (sel&15)==4 then
   if addr==0xff50 or addr==0xff52 then latch[addr]=v
   elseif (addr==0xff51 or addr==0xff53) and latch[addr-1] and
     latch[addr-1]>=0xb0 and latch[addr-1]<=0xb8 and (v&0x20)~=0 and not first then
    first=m.time:as_double();print(string.format('MUSIC KEY ON %.6f',first))
   end
  end
 end)
end
local boot,loaded,started,launch,marked,ended,second=false,false,false,false,false,false,false
emu.register_frame_done(function()
 local t=m.time:as_double()
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not installed and t>=40 then installed=true;install();mark('boot') end
 if not loaded and t>=45 then
  loaded=true;if case=='clock' or case=='player' or case=='repeat' then m.natkeyboard:post_coded('load /d1/clockpack{ENTER}') end
 end
 if not started and t>=52 then
  started=true;mark('before-play')
  if withplayer then
   local suffix=repeatcase and '' or ' &'
   m.natkeyboard:post_coded('/d1/cctopl -l 0 /d1/parity.vgm'..suffix..'{ENTER}')
  end
 end
 if repeatcase and first and not second and t>=first+21 then
  mark('after-foreground-'..pass);first=nil
  pass=pass+1;second=(pass==passes)
  local suffix=second and ' &' or ''
  m.natkeyboard:post_coded('/d1/cctopl -l 0 /d1/parity.vgm'..suffix..'{ENTER}')
 end
 if not launch and ((withplayer and (not repeatcase or second) and first and t>=first+1) or (not withplayer and t>=70)) then
  launch=true;mark('before-gshell');m.natkeyboard:post_coded('gshell{ENTER}');print('GSHELL COMMAND '..t)
 end
 if launch and not marked and t>=((first or 69)+6) then marked=true;mark('after-gshell') end
 if not ended and t>=stopat then
  ended=true;mark('final');f:close();a:close();maps:close();bus:close();print('PARITY GSHELL CAPTURE COMPLETE');m:exit()
 end
end)

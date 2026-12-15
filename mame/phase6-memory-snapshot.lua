-- Host-only EOU allocator snapshots. No guest writes beyond DOS/gshell input.
-- D.SysMem is 256 byte-per-page markers; D.BlkMap is byte-per-8 KiB block.
-- A free system-map page is not a promise of safe allocation: underlying
-- physical pages, contiguous runs, concurrent allocations and headroom matter.
local m=manager.machine
local function item(dev,key) return emu.item(assert(dev.items['0/'..key])) end
local mmu=item(m.devices[':gime'],'m_mmu')
local ram=item(m.devices[':ram'],'m_pointer')
local function sb(a) return ram:read(mmu:read(a//8192)*8192+a%8192) end
local function sw(a) return sb(a)*256+sb(a+1) end
local out=assert(os.getenv('PHASE6_MEMORY_DIR'))
local f=assert(io.open(out..'/memory.csv','w'))
f:write('time,phase,sysmap,physmap_start,physmap_end,system_free_pages,system_largest_run,physical_free_blocks,physical_total_blocks,kernel_match,gshell_pid\n')
local function emit(label)
 local base=sw(0x4e);local lo,hi=sw(0x40),sw(0x42)
 if base==0 or lo==0 or hi<lo or hi-lo>256 then print('INVALID_ALLOCATOR_POINTERS');return end
 local free,run,best=0,0,0
 for page=0x20,0xec do
  if sb(base+page)==0 then free=free+1;run=run+1;if run>best then best=run end else run=0 end
 end
 local phys=0;for p=lo,hi-1 do if sb(p)==0 then phys=phys+1 end end
 local match=sb(0x6a00)==0x87 and sb(0x6a01)==0xcd and sw(0x6a02)==3188 and sb(0x6a00+3185)==0xca and sb(0x6a00+3186)==0x0a and sb(0x6a00+3187)==0xeb
 local gpid=0;local tablebase=sw(0x48)
 for pid=1,63 do
  local desc=sb(tablebase+pid)*256
  if desc~=0 and sb(desc)==pid then
   local addr=sw(desc+17)
   local function pb(a) local block=sw(desc+64+2*(a//8192));if block>=256 then return 0 end;return ram:read(block*8192+a%8192) end
   if pb(addr)==0x87 and pb(addr+1)==0xcd then
    local noff=pb(addr+4)*256+pb(addr+5);local name=''
    for i=0,20 do local c=pb(addr+noff+i);name=name..string.char(c&127);if c&128~=0 then break end end
    if name:lower()=='gshell' then gpid=pid end
   end
  end
 end
 f:write(string.format('%.6f,%s,%04x,%04x,%04x,%d,%d,%d,%d,%s,%d\n',m.time:as_double(),label,base,lo,hi,free,best,phys,hi-lo,tostring(match),gpid))
 f:flush()
 m.screens[':screen']:snapshot(out..'/'..label..'.png')
end
local boot,one,launch,two,three=false,false,false,false,false
emu.register_frame_done(function()
 local t=m.time:as_double()
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not one and t>=50 then one=true;emit('boot') end
 if not launch and t>=55 then launch=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('gshell{ENTER}') end
 if not two and t>=75 then two=true;emit('gshell-start') end
 if not three and t>=100 then three=true;emit('gshell-later');f:close();m:exit() end
end)

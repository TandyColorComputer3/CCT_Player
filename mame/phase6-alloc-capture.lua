-- Optional host-only baseline observer. Use only isolated EOU boot and media.
-- CSV event times are MAME emulated seconds. No guest memory is modified.
local m=manager.machine
local cpu=m.devices[':maincpu']
assert(cpu.phase4_total_cycles, 'phase4 diagnostic cycle counter required')
local instruction=assert(io.open(assert(os.getenv('OPL_CAPTURE_DIR'))..'/instruction-context.csv','w'))
instruction:write('cycle,pc,task,pid,mask,physical_block,queue,state,desc_state,region,previous_cycle,previous_pc\n')
local sleeptrace=assert(io.open(assert(os.getenv('OPL_CAPTURE_DIR'))..'/sleep-events.csv','w'))
sleeptrace:write('cycle,kind,pc,x,queue,free,tick,last_deadline,signal,process_state,task,cc\n')
local allocfile=assert(io.open(assert(os.getenv('OPL_CAPTURE_DIR'))..'/alloc.csv','w'))
allocfile:write('cycle,kind,pid,request_or_b,cc,system_free_pages,largest_run,physical_free_blocks\n')
local memfile=assert(io.open(assert(os.getenv('OPL_CAPTURE_DIR'))..'/memory-audio.csv','w'))
memfile:write('cycle,relative_seconds,free_pages,largest_run,free_physical_blocks,total_physical_blocks,queue,driver_state\n')
local memmarks={}
local instruction_tap=nil
local regions={}
local driverdata=nil
local userhooks_installed=false
local progress_installed=false
local lastcontext=nil
local lastinstruction=nil
local instruction_gaps=assert(io.open(assert(os.getenv('OPL_CAPTURE_DIR'))..'/instruction-gaps.csv','w'))
instruction_gaps:write('start_cycle,end_cycle,last_pc,task,pid,mask,queue\n')
local mem=cpu.spaces.program
local gime=m.devices[':gime']
local function item(dev,key) return emu.item(assert(dev.items['0/'..key])) end
local mmu=item(gime,'m_mmu')
local regs=item(gime,'m_gime_registers')
local ram=item(m.devices[':ram'],'m_pointer')
local function sb(a) return ram:read(mmu:read(a//8192)*8192+a%8192) end
local function sw(a) return sb(a)*256+sb(a+1) end
local out=assert(os.getenv('OPL_CAPTURE_DIR'),'set OPL_CAPTURE_DIR')
local track=os.getenv('OPL_CAPTURE_TRACK') or '/h1/vgm/doom/11_I_Saw.vgm'
local playback_command=os.getenv('OPL_CAPTURE_COMMAND') or ('/d1/cctopl -l 0 '..track..' &')
local preload_command=os.getenv('OPL_CAPTURE_PRELOAD')
local preload2_command=os.getenv('OPL_CAPTURE_PRELOAD2')
local background_command=os.getenv('OPL_CAPTURE_BACKGROUND')
local play_at=tonumber(os.getenv('OPL_CAPTURE_PLAY_AT') or '48')
local gshell_offset=tonumber(os.getenv('OPL_CAPTURE_GSHELL_AFTER') or '5')
local gshell_enabled=os.getenv('OPL_CAPTURE_GSHELL') ~= '0'
local duration=tonumber(os.getenv('OPL_CAPTURE_SECONDS') or '45')
local crc=os.getenv('OPL_CAPTURE_DRIVER_CRC') or '7d546f'
local capacity=tonumber(os.getenv('OPL_CAPTURE_CAPACITY') or '240')
local lastoff=tonumber(os.getenv('OPL_CAPTURE_LAST_OFFSET') or '43')
local portlo=tonumber(os.getenv('OPL_CAPTURE_PORT_LO') or '65360')
local porthi=tonumber(os.getenv('OPL_CAPTURE_PORT_HI') or '65363')
local sz=tonumber(os.getenv('OPL_CAPTURE_DRIVER_SIZE') or '1402')
local irq=tonumber(os.getenv('OPL_CAPTURE_IRQ_OFFSET') or '684')
local app=tonumber(os.getenv('OPL_CAPTURE_APPEND_OFFSET') or '497')
local stateoff=tonumber(os.getenv('OPL_CAPTURE_STATE_OFFSET') or '42')
local countoff=tonumber(os.getenv('OPL_CAPTURE_COUNT_OFFSET') or '38')
local tickoff=tonumber(os.getenv('OPL_CAPTURE_TICK_OFFSET') or '36')
local budgetoff=tonumber(os.getenv('OPL_CAPTURE_BUDGET_OFFSET') or '45')
local underoff=tonumber(os.getenv('OPL_CAPTURE_UNDER_OFFSET') or '47')
local okoff=tonumber(os.getenv('OPL_CAPTURE_OK_OFFSET') or '311')
local f=assert(io.open(out..'/events.csv','w'))
f:write('time,kind,address,value,count,tick,state,budget,under,current,cycle\n')
local taps={}
local driver=false
local first=nil
local failuretime=nil
local gshell=false
local lastframe=-1
local inirq=nil
local producer=nil
local seen_processes={}
local function report_process(pid)
 if pid==0 then return end
 local proc=sb(sw(0x48)+pid)*256
 if proc==0 or sb(proc)~=pid then return end
 local function pb(addr)
  local block=sw(proc+64+2*(addr//8192))
  if block>=256 then return 0 end
  return ram:read(block*8192+addr%8192)
 end
 local base=sw(proc+17)
 if pb(base)~=0x87 or pb(base+1)~=0xcd then return end
 local off=pb(base+4)*256+pb(base+5)
 local name=''
 for i=0,28 do
  local b=pb(base+off+i);name=name..string.char(b&127)
  if b&128~=0 then break end
 end
 local key=pid..':'..name
 if not seen_processes[key] then
  seen_processes[key]=true
  print(string.format('%.6f PROCESS pid=%d module=%s priority=%d base=%04x DAT=%04x:%04x:%04x:%04x:%04x:%04x:%04x:%04x',m.time:as_double(),pid,name,sb(proc+10),base,sw(proc+64),sw(proc+66),sw(proc+68),sw(proc+70),sw(proc+72),sw(proc+74),sw(proc+76),sw(proc+78)))
 end
end
local function event(kind,addr,value,u)
 local count,tick,state,budget,under='','','','',''
 if u then count=sw(u+countoff);tick=sw(u+tickoff);state=sb(u+stateoff);budget=sw(u+budgetoff);under=sw(u+underoff) end
 local current=sb(sw(0x50))
 f:write(string.format('%.6f,%s,%04x,%02x,%s,%s,%s,%s,%s,%d,%d\n',m.time:as_double(),kind,addr,value,tostring(count),tostring(tick),tostring(state),tostring(budget),tostring(under),current,cpu.phase4_total_cycles))
end
local function finddriver()
 if driver or m.time:as_double()<50 then return end
 for a=0,0xfe00-sz do
  if sb(a)==0x87 and sb(a+1)==0xcd and sw(a+2)==sz and string.format('%02x%02x%02x',sb(a+sz-3),sb(a+sz-2),sb(a+sz-1))==crc then
   driver=true;event('driver',a,0)
   if sb(0xf000)==0x87 and sb(0xf001)==0xcd and sw(0xf002)==3805 and sb(0xf000+3802)==0x9d and sb(0xf000+3803)==0x89 and sb(0xf000+3804)==0xbe and sb(0xf82e)==0xec and sb(0xf87e)==0x35 then
    print('ALLOCATOR Krn_9D89BE matched')
    local function alloc_hook(addr,kind)
     taps[#taps+1]=mem:install_read_tap(addr,addr,'phase6-alloc-'..kind,function(address,data)
      if (regs:read(1)&1)~=0 or cpu.state.PC.value~=address+1 then return end
      local d=sw(0x50);local pid=d==0 and 0 or sb(d)
      local map=sw(0x4e);local lo,hi=sw(0x40),sw(0x42)
      local free,run,best=0,0,0
      if map==0 or hi<lo or hi-lo>256 then return end
      for p=0x20,0xec do if sb(map+p)==0 then free=free+1;run=run+1;if run>best then best=run end else run=0 end end
      local phys=0;for p=lo,hi-1 do if sb(p)==0 then phys=phys+1 end end
      local value
      if kind=='request' then value=sw(cpu.state.U.value+1)
      elseif kind=='dat-check' then
       -- F$AllImg has just checked the existing DAT block's RAMinUse marker.
       -- Y was post-incremented by two; encode block*256+marker, or 65535.
       local y=cpu.state.Y.value
       local block=y>=2 and sw(y-2) or 65535
       value=block<256 and block*256+sb(lo+block) or 65535
      else value=cpu.state.B.value end
      allocfile:write(string.format('%d,%s,%d,%d,%02x,%d,%d,%d\n',cpu.phase4_total_cycles,kind,pid,value,cpu.state.CC.value,free,best,phys))
     end)
    end
    alloc_hook(0xf82e,'request');alloc_hook(0xf87e,'return')
    if sb(0xf9c8)==0x26 then alloc_hook(0xf9c8,'dat-check') else print('ALLOCATOR DAT CHECK NOT MATCHED') end
   else print('ALLOCATOR KERNEL NOT MATCHED') end
   -- The process-queue addresses are EOU-build-dependent. Identify the
   -- actual in-memory KrnP2 against OS9Boot's size/CRC before interpreting
   -- queue samples; absence is explicitly UNKNOWN, not silent validation.
   local kernel=nil
   for k=0,0xfe00-3188 do
    if sb(k)==0x87 and sb(k+1)==0xcd and sw(k+2)==3188 and
       sb(k+3185)==0xca and sb(k+3186)==0x0a and sb(k+3187)==0xeb then kernel=k;break end
   end
   -- Match boot module identities by observed header, exact size and CRC.
   for _,want in ipairs({{'KrnP2',3188,'ca0aeb'},{'IOMan',2593,'40d032'},{'CoWin',7537,'3c70c2'},{'RBF',4751,'53b416'},{'SCF',1918,'3508dd'},{'VTIO',2952,'156c70'}}) do
    for b=0,0xfe00-want[2] do
     if sb(b)==0x87 and sb(b+1)==0xcd and sw(b+2)==want[2] and string.format('%02x%02x%02x',sb(b+want[2]-3),sb(b+want[2]-2),sb(b+want[2]-1))==want[3] then
      print(string.format('SYSTEM_MODULE %s base=%04x end=%04x crc=%s',want[1],b,b+want[2]-1,want[3]));regions[#regions+1]={name=want[1],lo=b,hi=b+want[2]-1};break
     end
    end
   end
   local image={}
   for i=0,7 do image[#image+1]=string.format('%02x',mmu:read(i)) end
   print(string.format('%.6f KERNEL KrnP2_CA0AEB=%s system_DAT=%s Proc=%04x PrcDBT=%04x AProcQ=%04x WProcQ=%04x SProcQ=%04x',
    m.time:as_double(),kernel and string.format('%04x',kernel) or 'NOT_FOUND',table.concat(image,':'),
    sw(0x50),sw(0x48),sw(0x52),sw(0x54),sw(0x56)))
   local function hook(off,kind)
    taps[#taps+1]=mem:install_read_tap(a+off,a+off,'audio-probe-'..kind,function(addr,data)
     if (regs:read(1)&1)==0 and cpu.state.PC.value==addr+1 then
      local u=cpu.state.U.value
      if kind=='irq' then inirq=u;driverdata=u end
      if kind=='append' and not producer then producer=sb(sw(0x50)) end
      if kind=='irq' and sb(u+stateoff)==1 and not first then first=m.time:as_double();event('start',addr,0,u) end
      if kind=='irq' and sb(u+stateoff)==3 and not failuretime then failuretime=m.time:as_double() end
      event(kind,addr,0,u)
     end
    end)
   end
   hook(irq,'irq');hook(app,'append')
   -- Optional diagnostic instruction taps. Decimal module-relative offsets
   -- must come from the exact matched listing; read-only, no guest changes.
   for offset,label in (os.getenv('OPL_CAPTURE_EXTRA') or ''):gmatch('(%d+):([%w_%-]+)') do
    hook(tonumber(offset),label)
   end
   taps[#taps+1]=mem:install_read_tap(a+okoff,a+okoff,'audio-probe-irq-exit',function(addr,data)
    if inirq and (regs:read(1)&1)==0 and cpu.state.PC.value==addr+1 then
     event('irq-exit',addr,0,inirq);inirq=nil
    end
   end)
   taps[#taps+1]=mem:install_write_tap(0xff7f,0xff7f,'audio-mpi',function(addr,data) if first then event('mpi',addr,data) end end)
   taps[#taps+1]=mem:install_write_tap(portlo,porthi,'audio-port',function(addr,data) if first then event('write',addr,data) end end)
   return
  end
 end
end
local function typecommand(s)
 print(string.format('%.3f COMMAND %s',m.time:as_double(),s))
 m.natkeyboard.in_use=true;m.natkeyboard:post_coded(s..'{ENTER}')
end
local didboot=false
local didpreload=false
local didpreload2=false
local didbackground=false
local didtrack=false
emu.register_frame_done(function()
 local t=m.time:as_double()
 if not didboot and t>=3 then didboot=true;typecommand('DOS') end
 if preload_command and not didpreload and t>=35 then didpreload=true;typecommand(preload_command) end
 if preload2_command and not didpreload2 and t>=44 then didpreload2=true;typecommand(preload2_command) end
 if background_command and not didbackground and t>=52 then didbackground=true;typecommand(background_command) end
 if not didtrack and t>=play_at then didtrack=true;typecommand(playback_command) end
 finddriver()
 if driver and not progress_installed and os.getenv('OPL_CAPTURE_SILENT_PROGRESS')=='1' then
  local tablebase=sw(0x48)
  for pid=1,63 do
   local desc=sb(tablebase+pid)*256
   if desc~=0 and sb(desc)==pid then
    local base=sw(desc+17)
    local function pb(addr)
     local block=sw(desc+64+2*(addr//8192))
     return block<256 and ram:read(block*8192+addr%8192) or 0
    end
    -- Do not bind to a transient loading image at logical zero; wait for
    -- the process's actual primary module mapping before installing the tap.
    if base>=0x2000 and pb(base)==0x87 and pb(base+1)==0xcd and pb(base+2)*256+pb(base+3)==49 and pb(base+46)==0xe1 and pb(base+47)==0x78 and pb(base+48)==0x42 then
     local addr=base+28
     taps[#taps+1]=mem:install_read_tap(addr,addr,'phase5-silent-progress',function(address,data)
      if (regs:read(1)&1)==1 and cpu.state.PC.value==address+1 and sb(sw(0x50))==pid then event('silent-progress',address,0) end
     end)
     progress_installed=true
     print(string.format('%.6f SILENT_PROGRESS pid=%d base=%04x crc=e17842',t,pid,base));break
    end
   end
  end
 end
 if producer and not userhooks_installed and os.getenv('OPL_CAPTURE_USER_CRC') then
  local desc=sb(sw(0x48)+producer)*256
  local base=desc~=0 and sw(desc+17) or 0
  local function pb(addr)
   local block=sw(desc+64+2*(addr//8192))
   if block>=256 then return 0 end
   return ram:read(block*8192+addr%8192)
  end
  local n=tonumber(os.getenv('OPL_CAPTURE_USER_SIZE'))
  if desc~=0 and sb(desc)==producer and pb(base)==0x87 and pb(base+1)==0xcd and pb(base+2)*256+pb(base+3)==n and string.format('%02x%02x%02x',pb(base+n-3),pb(base+n-2),pb(base+n-1))==os.getenv('OPL_CAPTURE_USER_CRC') then
   print(string.format('%.6f USER_HOOKS pid=%d base=%04x size=%d',t,producer,base,n))
   for off,label in (os.getenv('OPL_CAPTURE_USER') or ''):gmatch('(%d+):([%w_%-]+)') do
    local addr=base+tonumber(off)
    taps[#taps+1]=mem:install_read_tap(addr,addr,'phase4-user-'..label,function(address,data)
     if (regs:read(1)&1)==1 and cpu.state.PC.value==address+1 and sb(sw(0x50))==producer then
      local value=label=='user-pair-return' and (cpu.state.X.value & 255) or label=='producer-get-return' and (cpu.state.Y.value & 255) or cpu.state.CC.value
      event(label,address,value)
      if label:find('sleep') or label:find('yield') then
       local d=sw(0x50);local q=driverdata and sw(driverdata+countoff) or -1
       local tick=driverdata and sw(driverdata+tickoff) or -1
       local last=driverdata and sw(driverdata+lastoff) or -1
       sleeptrace:write(string.format('%d,%s,%04x,%d,%d,%d,%d,%d,%d,%d,%d,%02x\n',cpu.phase4_total_cycles,label,address,cpu.state.X.value,q,q<0 and -1 or capacity-q,tick,last,sb(d+25),sb(d+12),regs:read(1)&1,cpu.state.CC.value))
      end
     end
    end)
   end
   userhooks_installed=true
  end
 end
 if first then
  for _,at in ipairs({1,3.1,5}) do
   if not memmarks[at] and t>=first+at then
    memmarks[at]=true
    local map=sw(0x4e);local lo,hi=sw(0x40),sw(0x42)
    local free,run,best=0,0,0
    if map~=0 and hi>=lo and hi-lo<=256 then
     for p=0x20,0xec do if sb(map+p)==0 then free=free+1;run=run+1;if run>best then best=run end else run=0 end end
     local phys=0;for p=lo,hi-1 do if sb(p)==0 then phys=phys+1 end end
     local q=driverdata and sw(driverdata+countoff) or -1
     local state=driverdata and sb(driverdata+stateoff) or -1
     memfile:write(string.format('%d,%.6f,%d,%d,%d,%d,%d,%d\n',cpu.phase4_total_cycles,t-first,free,best,phys,hi-lo,q,state));memfile:flush()
    else print('INVALID_MEMORY_MAP') end
   end
  end
 end
 if first and not instruction_tap and t>=first+1.9 and t<first+3.55 then
  print(string.format('%.6f CYCLE_TRACE_START cycles=%d',t,cpu.phase4_total_cycles))
  instruction_tap=mem:install_read_tap(0,0xffff,'phase4-instruction-context',function(addr,data)
   local pc=cpu.state.PC.value
   if pc~=addr+1 then return end
   local task=regs:read(1)&1
   local current=sw(0x50)
   local pid=current==0 and 0 or sb(current)
   local mask=cpu.state.CC.value & 0x50
   local block=mmu:read(task*8+(addr//8192))
   local cycle=cpu.phase4_total_cycles
   if lastinstruction and cycle-lastinstruction.cycle>1000 then
    instruction_gaps:write(string.format('%d,%d,%04x,%d,%d,%02x,%d\n',lastinstruction.cycle,cycle,lastinstruction.pc,lastinstruction.task,lastinstruction.pid,lastinstruction.mask,lastinstruction.queue))
   end
   local previous=lastinstruction
   lastinstruction={cycle=cycle,pc=addr,task=task,pid=pid,mask=mask,queue=driverdata and sw(driverdata+countoff) or -1}
   local region=task==1 and 'user-map' or 'system-other'
   if task==0 then for _,r in ipairs(regions) do if addr>=r.lo and addr<=r.hi then region=r.name;break end end end
   local key=string.format('%d:%d:%d:%d:%s',task,pid,mask,block,region)
   if key~=lastcontext then
    lastcontext=key
    report_process(pid)
    local count=driverdata and sw(driverdata+countoff) or -1
    local state=driverdata and sb(driverdata+stateoff) or -1
    local ds=current==0 and -1 or sb(current+12)
    instruction:write(string.format('%d,%04x,%d,%d,%02x,%d,%d,%d,%d,%s,%d,%04x\n',cpu.phase4_total_cycles,addr,task,pid,mask,block,count,state,ds,region,previous and previous.cycle or cycle,previous and previous.pc or addr))
   end
  end)
 end
 if instruction_tap and t>=first+3.55 then
  instruction_tap:remove();instruction_tap=nil
  print(string.format('%.6f CYCLE_TRACE_STOP cycles=%d',t,cpu.phase4_total_cycles))
 end
 if first and producer and not failuretime then
  report_process(sb(sw(0x50)))
  local tablebase=sw(0x48)
  local desc=sb(tablebase+producer)*256
  if desc~=0 and sb(desc)==producer then
   local function contains(head)
    local p=sw(head);local seen={}
    for _=1,64 do
     if p==0 or seen[p] then return false end
     if p==desc then return true end
     seen[p]=true;p=sw(p+13)
    end
    return false
   end
   local where='none'
   if contains(0x52) then where='active'
   elseif contains(0x54) then where='wait'
   elseif contains(0x56) then where='sleep' end
   event('proc-'..where,desc,sb(desc+12))
  end
 end
 if gshell_enabled and first and not gshell and t>=first+gshell_offset then gshell=true;typecommand('gshell') end
 if gshell and t<first+20 and math.floor(t*2)~=lastframe then
  lastframe=math.floor(t*2);m.screens[':screen']:snapshot(string.format('%s/screen-%04d.png',out,lastframe))
 end
 if first and t>=first+duration then
  m.screens[':screen']:snapshot(out..'/final.png')
  allocfile:close();memfile:close();sleeptrace:close();instruction_gaps:close();instruction:close();f:close();m:exit()
 end
 if failuretime and t>=failuretime+3 then
  m.screens[':screen']:snapshot(out..'/underrun.png')
  allocfile:close();memfile:close();sleeptrace:close();instruction_gaps:close();instruction:close();f:close();m:exit()
 end
 if not first and t>=130 then
  m.screens[':screen']:snapshot(out..'/no-start.png')
  allocfile:close();memfile:close();sleeptrace:close();instruction_gaps:close();instruction:close();f:close();m:exit()
 end
end)

-- Optional host-only baseline observer. Use only isolated EOU boot and media.
-- CSV event times are MAME emulated seconds. No guest memory is modified.
local m=manager.machine
local cpu=m.devices[':maincpu']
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
f:write('time,kind,address,value,count,tick,state,budget,under,current\n')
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
  print(string.format('%.6f PROCESS pid=%d module=%s priority=%d',m.time:as_double(),pid,name,sb(proc+10)))
 end
end
local function event(kind,addr,value,u)
 local count,tick,state,budget,under='','','','',''
 if u then count=sw(u+countoff);tick=sw(u+tickoff);state=sb(u+stateoff);budget=sw(u+budgetoff);under=sw(u+underoff) end
 local current=sb(sw(0x50))
 f:write(string.format('%.6f,%s,%04x,%02x,%s,%s,%s,%s,%s,%d\n',m.time:as_double(),kind,addr,value,tostring(count),tostring(tick),tostring(state),tostring(budget),tostring(under),current))
end
local function finddriver()
 if driver or m.time:as_double()<50 then return end
 for a=0,0xfe00-sz do
  if sb(a)==0x87 and sb(a+1)==0xcd and sw(a+2)==sz and string.format('%02x%02x%02x',sb(a+sz-3),sb(a+sz-2),sb(a+sz-1))==crc then
   driver=true;event('driver',a,0)
   -- The process-queue addresses are EOU-build-dependent. Identify the
   -- actual in-memory KrnP2 against OS9Boot's size/CRC before interpreting
   -- queue samples; absence is explicitly UNKNOWN, not silent validation.
   local kernel=nil
   for k=0,0xfe00-3188 do
    if sb(k)==0x87 and sb(k+1)==0xcd and sw(k+2)==3188 and
       sb(k+3185)==0xca and sb(k+3186)==0x0a and sb(k+3187)==0xeb then kernel=k;break end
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
      if kind=='irq' then inirq=u end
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
   taps[#taps+1]=mem:install_write_tap(0xff50,0xff53,'audio-port',function(addr,data) if first then event('write',addr,data) end end)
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
  f:close();m:exit()
 end
 if failuretime and t>=failuretime+3 then
  m.screens[':screen']:snapshot(out..'/underrun.png')
  f:close();m:exit()
 end
 if not first and t>=130 then
  m.screens[':screen']:snapshot(out..'/no-start.png')
  f:close();m:exit()
 end
end)

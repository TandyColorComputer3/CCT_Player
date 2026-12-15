-- Read-only observer for the matched 2 MB EOU boot. Record each change
-- in process identity, including parent PID, plus the actual cartridge bus.
local machine = manager.machine
local cpu = machine.devices[':maincpu']
local mem = cpu.spaces.program
local out = assert(os.getenv('OWNER_OUT'))
local mode = assert(os.getenv('OWNER_MODE'))
local chip = assert(os.getenv('OWNER_CHIP'))
local duration = tonumber(os.getenv('OWNER_SECONDS') or '105')
local function item(device, key)
    return emu.item(assert(machine.devices[device].items['0/'..key]))
end
local ram = item(':ram','m_pointer')
local mmu = item(':gime','m_mmu')
local regs = item(':gime','m_gime_registers')
local function byte(a) return ram:read(mmu:read(a//8192)*8192+a%8192) end
local function word(a) return byte(a)*256+byte(a+1) end
local function now() return machine.time:as_double() end
local bus = assert(io.open(out..'/bus.csv','w'))
bus:write('time,kind,address,value\n')
local taps = {}
local action=os.getenv('OWNER_ACTION') or 'echo owner-returned'
local warmup=os.getenv('OWNER_WARMUP')=='1'
local replayAt=tonumber(os.getenv('OWNER_REPLAY_AT'))
local replayMode=os.getenv('OWNER_REPLAY_MODE') or 'w'
local replayed=false
local playAt=warmup and 76 or 48
local actionAt=tonumber(os.getenv('OWNER_ACTION_AT')) or playAt+17
local selected,pairsSeen=nil,0
local function observe(addr, value)
    local kind = addr == 0xff7f and 'mpi' or 'write'
    bus:write(string.format('%.9f,%s,%04x,%02x\n',now(),kind,addr,value))
    if addr==0xff7f then selected=value&15 end
    if now()>=playAt and selected==4 and (addr==0xff51 or addr==0xff53) then
        pairsSeen=pairsSeen+1
        -- PrepareOPL sends a 55-pair mute and two mode writes.
        if pairsSeen==58 and os.getenv('OWNER_AFTER_WRITE') then
            actionAt=now()+tonumber(os.getenv('OWNER_AFTER_WRITE'))
        end
    end
end
local function processes()
    local result = {}
    for pid=1,63 do
        local desc = byte(word(0x48)+pid)*256
        if desc ~= 0 and byte(desc)==pid then
            local function read(a)
                if a>=65536 then return 0 end
                local block = word(desc+64+2*(a//8192))
                return block<256 and ram:read(block*8192+a%8192) or 0
            end
            local base = word(desc+17)
            if read(base)==0x87 and read(base+1)==0xcd then
                local name = base+read(base+4)*256+read(base+5)
                local chars = {}
                for j=0,24 do
                    local b = read(name+j)
                    chars[#chars+1]=string.char(b&127)
                    if b>=128 then break end
                end
                local label=table.concat(chars)
                if label:match('^%g+$') then
                    result[#result+1]=string.format('%d(%d)=%s',pid,byte(desc+1),label)
                end
            end
        end
    end
    return table.concat(result,' ')
end
local function snapshot(name)
    machine.screens[':screen']:snapshot(out..'/'..name..'.png')
    local maps = assert(io.open(out..'/'..name..'.map','wb'))
    for i=0,255 do maps:write(string.char(byte(word(0x4e)+i))) end
    for i=word(0x40),word(0x42)-1 do maps:write(string.char(byte(i))) end
    for i=0,7 do maps:write(string.char(mmu:read(i))) end
    maps:close()
    -- The GIME can still show the previous mapping during F$SRqMem.
    -- Capture the OS's eight DAT words separately at settled checkpoints.
    local dat=assert(io.open(out..'/'..name..'.dat','wb'))
    for i=0,15 do dat:write(string.char(byte(word(0x4c)+i))) end
    dat:close()
    print(now(),'SNAPSHOT',name,processes())
    -- Raw tables are kept separate from the legacy map comparison.
    local vectors=assert(io.open(out..'/'..name..'.svc','wb'))
    for _,ptr in ipairs({0xc2,0xc8}) do
        local base=word(ptr)
        for i=0,255 do vectors:write(string.char(byte(base+i))) end
    end
    vectors:close()
    -- Include both complete polling tables from this EOU IOMan. Entries
    -- are contiguous, with one two-byte VIRQ pointer per polling slot.
    local poll,virq=word(0x82),word(0xb0)
    local count=byte(word(0x24)+12)
    assert(virq>poll and count>0 and count<128)
    local irq=assert(io.open(out..'/'..name..'.irq','wb'))
    for i=poll,virq+count*2-1 do irq:write(string.char(byte(i))) end
    irq:close()
end
local function command(s)
    print(now(),'COMMAND',s)
    machine.natkeyboard.in_use=true
    machine.natkeyboard:post_coded(s..'{ENTER}')
end
-- Identify the loaded module by header, length and CRC, then use only
-- offsets from this build. Read taps do not modify the code being timed.
local function file(name)
    local f=assert(io.open(out..'/'..name,'rb'))
    local data=f:read('a')
    f:close()
    return data
end
local driver=file('oplstream')
local symbols={}
for name,hex in file('oplstream.lst'):gmatch('%[ G%] ([%w_]+)%s+(%x+)') do
    symbols[name]=tonumber(hex,16)
end
local mapped,irqStart
local trace
local polling
local worker
local mapStart,maxWindow=0,0
local copies,errors,irqCount,maxRun,maxEnd=0,0,0,0,0
local assisted,locked,maxAssist=0,0,0
local irqMasks,irqSeconds,irqPeak,irqPairs,irqEntryPairs=0,0,0,0,0
local function serviceEntry()
    return word(word(0xc8)+2*symbols.OPL_Service)
end
-- A new session may occupy a different address, or reuse the old one.
-- Keep one trace across launches and exactly one set of taps per address.
local watched={}
local service=assert(io.open(out..'/service.csv','w'))
service:write('time,tick,count,current_pid,previous_overruns\n')
local function watchDriver(base)
    if watched[base] then return end
    watched[base]=true
    local function hook(name,callback)
        local pc=base+assert(symbols[name])
        taps[#taps+1]=mem:install_read_tap(pc,pc,name,function(addr)
            if (regs:read(1)&1)~=0 or cpu.state.PC.value~=addr+1 then return end
            if symbols.OPL_Call then
                if serviceEntry()~=base+symbols.OPL_Call then return end
            elseif word(base)~=0x87cd or word(base+2)~=#driver then return end
            callback(cpu.state.U.value)
        end)
    end
    if polling then polling.watch(base,hook) end
    if worker then worker.watch(base,hook) end
    if symbols.OPL_AssistLocked then
        hook('OPL_AssistLocked',function() locked=now() end)
        hook('OPL_AssistRelease',function()
            assisted=assisted+1
            maxAssist=math.max(maxAssist,(now()-locked)*1000000)
        end)
        hook('OPL_AssistDone',function()
            maxAssist=math.max(maxAssist,(now()-locked)*1000000)
        end)
    end
    if symbols.RingMapped then
        hook('RingMapped',function()
            if mapped or (cpu.state.CC.value&0x50)~=0x50 then errors=errors+1 end
            mapped=mmu:read(5)
            mapStart=now()
        end)
        hook('RingRestored',function()
            if mapped~=mmu:read(5) then errors=errors+1 end
            maxWindow=math.max(maxWindow,(now()-mapStart)*1000000)
            copies=copies+1
            mapped=nil
        end)
    end
    hook('IRQ',function(u)
        if byte(u+symbols.State)==1 then
            irqStart=now()
            if trace then trace.record('player',word(u+symbols.Count)) end
            if (cpu.state.CC.value&0x50)~=0x50 then irqMasks=irqMasks+1 end
            irqEntryPairs=pairsSeen
            service:write(string.format('%.7f,%d,%d,%d,%d\n',irqStart,
                (word(u+symbols.Ticks)+1)&65535,word(u+symbols.Count),
                byte(word(0x50)),word(u+symbols.Budgets)))
        end
    end)
    hook('OK',function(u)
        if not irqStart then return end
        local ms=(now()-irqStart)*1000
        if trace then trace.record('exit',pairsSeen-irqEntryPairs) end
        irqCount=irqCount+1
        irqStart=nil
        local state=byte(u+symbols.State)
        irqSeconds=irqSeconds+ms/1000
        if state==1 then
            maxRun=math.max(ms,maxRun)
            irqPeak=math.max(irqPeak,pairsSeen-irqEntryPairs)
            irqPairs=irqPairs+pairsSeen-irqEntryPairs
        else
            maxEnd=math.max(ms,maxEnd)
            print(now(),'END state/budgets/underruns',state,word(u+symbols.Budgets),word(u+symbols.Unders))
        end
    end)
end
local function findDriver()
    if symbols.OPL_Call then
        local entry=serviceEntry()
        if entry==0 then return end
        local base=entry-symbols.OPL_Call
        for off=symbols.OPL_Code,symbols.OPL_Data-1 do
            if byte(base+off)~=driver:byte(off+1) then return end
        end
        print(now(),'PAGED base/entry/bytes',base+symbols.OPL_Code,entry,symbols.OPL_Size)
        watchDriver(base)
        return true
    end
    for a=0x2000,0xfe00-#driver do
        if word(a)==0x87cd and word(a+2)==#driver and
           word(a+#driver-3)==string.unpack('>I2',driver,-3) and byte(a+#driver-1)==driver:byte(-1) then
            print(now(),'DRIVER',a)
            watchDriver(a)
            return true
        end
    end
end
-- Observe the return from I$Open in the launcher itself. Verify the
-- caller and module mapping before interpreting carry and B.
local function watchOpen()
    local offset=tonumber(file('launcher.lst'):match('%[ G%] OPL_AfterOpen%s+(%x+)'),16)
    local launcher=file('launcher')
    for slot=0,7 do
        local base=slot*8192
        local pc=base+offset
        taps[#taps+1]=mem:install_read_tap(pc,pc,'open-result',function(addr)
            if cpu.state.PC.value~=addr+1 or (regs:read(1)&1)==0 then return end
            local desc=word(0x50)
            if word(desc+17)~=base then return end
            local block=word(desc+64+slot*2)
            for i=1,#launcher do
                if ram:read(block*8192+i-1)~=launcher:byte(i) then return end
            end
            local err=(cpu.state.CC.value&1)==1 and cpu.state.B.value or 0
            print(now(),'OPEN pid/error',byte(desc),err)
        end)
    end
end
local function install()
    if symbols.OPL_Call then watchOpen() end
    if os.getenv('OWNER_WORKER_TRACE')=='1' then
        assert(symbols.OPL_ArmQuiet,'worker trace requires the quiet driver')
        worker=dofile('mame/owner-worker.lua')(out,file,cpu,mem,regs,ram,byte,word,now,taps,symbols,serviceEntry)
    end
    if symbols.OPL_ArmQuiet or os.getenv('OWNER_POLL')=='1' then
        assert(symbols.OPL_Call,'poll trace requires the paged service')
        polling=dofile('mame/owner-poll.lua')(out,cpu,mem,regs,byte,word,now,taps,symbols,serviceEntry)
    end
    assert(word(0xf000)==0x87cd and word(0xf002)==3805 and word(0xfeda)==0x9d89 and byte(0xfedc)==0xbe)
    assert(byte(0xf82e)==0xec and byte(0xf87e)==0x35)
    for _,addr in ipairs({0xff7f,0xff50,0xff51,0xff52,0xff53,0xff41,0xff5e,0xff5f}) do
        taps[#taps+1]=mem:install_write_tap(addr,addr,'music'..addr,observe)
    end
    local request
    assert(byte(0xf9c8)==0x26)
    taps[#taps+1]=mem:install_read_tap(0xf9c8,0xf9c8,'dat-check',function(addr)
        if (regs:read(1)&1)==0 and cpu.state.PC.value==addr+1 and (cpu.state.CC.value&4)==0 then
            local block=word(cpu.state.Y.value-2)
            print(now(),'DAT REJECT block/marker',block,byte(word(0x40)+block))
        end
    end)
    -- An unmarked page can still belong to a DAT slot mapped to code.
    -- Log raw system markers and actual DAT alongside the allocation result.
    local alloc=assert(io.open(out..'/alloc.csv','w'))
    alloc:write('time,pid,requested,error,base,system_DAT,free_pages\n')
    taps[#taps+1]=mem:install_read_tap(0xf82e,0xf82e,'request',function(addr)
        if (regs:read(1)&1)==0 and cpu.state.PC.value==addr+1 then
            request=word(cpu.state.U.value+1)
        end
    end)
    taps[#taps+1]=mem:install_read_tap(0xf87e,0xf87e,'allocation',function(addr)
        if (regs:read(1)&1)~=0 or cpu.state.PC.value~=addr+1 then return end
        local err=(cpu.state.CC.value&1)==1 and cpu.state.B.value or 0
        local pid=byte(word(0x50))
        if err~=0 then print(now(),'ALLOC FAIL',pid,err,request) end
        local dat,free={},{}
        for i=0,7 do dat[#dat+1]=string.format('%02x',mmu:read(i)) end
        for i=32,236 do
            if byte(word(0x4e)+i)==0 then free[#free+1]=string.format('%02x',i) end
        end
        alloc:write(string.format('%.6f,%d,%d,%d,%04x,%s,%s\n',now(),pid,request,err,
            err==0 and word(cpu.state.U.value+10) or 0,table.concat(dat),table.concat(free)))
        alloc:flush()
    end)
end
-- Use the desktop menu, then switch to a Shell to try a directory read.
-- A click is only a stimulus. Check process names and screenshots separately.
local events={}
local function widgets()
    local delay=tonumber(os.getenv('OWNER_SWITCH_DELAY') or '0')
    assert(delay>=0 and delay<=10 and delay%1==0)
    if os.getenv('OWNER_GAP')=='1' then
        events[49.5+delay]=function()
            trace=dofile('mame/owner-gap.lua')(out,item,mem,regs,byte,word,now)
        end
    end
    local ports=machine.ioport.ports
    local x=ports[':joystick_rx'].fields['AD Stick X']
    local y=ports[':joystick_ry'].fields['AD Stick Y']
    local button=ports[':joystick_buttons'].fields['Right Button 1']
    local function click(t,h,v)
        events[t-1]=function() x:set_value(h); y:set_value(v) end
        events[t]=function() button:set_value(1) end
        events[t+.2]=function() button:set_value(0) end
    end
    click(16,38,18)
    click(19,77,104)
    click(22,0,0)
    click(25,0,0)
    events[28]=function() snapshot('calculator') end
    if action=='widgets' then
        click(34,36,18)
        click(37,77,185)
        click(40,360,0)
        click(43,360,0)
    end
    events[46]=function() snapshot('calendar') end
    for _,p in pairs(ports) do
        for _,field in pairs(p.fields) do
            if field.name=='CLEAR' then
                local function swap(label)
                    local at=label>=50 and label+delay or label
                    events[at]=function()
                        if trace and label==50 then trace.record('clear',label) end
                        field:set_value(1)
                    end
                    events[at+.2]=function() field:clear_value() end
                    events[at+1]=function() snapshot('window'..label) end
                end
                swap(30)
                if action=='widgets' then swap(48) end
                swap(50)
                swap(52)
            end
        end
    end
    events[55+delay]=function() command('dir /h1') end
    events[62+delay]=function() snapshot('directory') end
    if duration>actionAt+80 then
        events[duration-actionAt-10]=function() command('dir /h1') end
    end
end
local boot,installed,started,followup,marked,done,previous,found,warming
local scanAt,scanEnd=51.5,57
emu.register_frame_done(function()
    local t=now()
    if done then return end
    if t>=3 and not boot then boot=true; command('DOS') end
    if t<42 then return end
    if not installed then installed=true; install(); snapshot('before') end
    if chip=='o' and (mode~='idle' or replayed) and not found and t>=scanAt and t<scanEnd then
        found=findDriver()
        scanAt=t+.1
    end
    local current=processes()
    if current~=previous then print(t,current); previous=current end
    if warmup and not warming and t>=48 then
        warming=true
        command('/h1/ownerprobe w o /h1/parity')
    end
    if not started and t>=playAt then
        started=true
        if warmup then
            snapshot('after-warmup')
            found,scanAt,scanEnd=false,t+3,t+9
        end
        if mode~='idle' then command('/h1/ownerprobe '..mode..' '..chip..' /h1/song') end
    end
    if not followup and t>=actionAt then
        followup=true
        snapshot('during')
        if action=='widgets' or action=='calc' then
            command('gshell')
            widgets()
        elseif action=='counter' then
            command('/h1/cctcount')
            for at=6,20 do events[at]=function() snapshot('counter'..at) end end
        elseif action~='' then command(action) end
    end
    for at,run in pairs(events) do
        if t>=actionAt+at then run(); events[at]=nil end
    end
    if replayAt and not replayed and t>=replayAt then
        replayed=true
        snapshot('before-replay')
        found,scanAt,scanEnd=false,t+3,t+9
        command('/h1/ownerprobe '..replayMode..' o /h1/song')
        events[t-actionAt+15]=function()
            snapshot('replay')
            if replayMode=='d' then command('dir /h1') end
        end
        if replayMode=='d' then
            events[t-actionAt+22]=function() snapshot('replay-directory') end
        end
    end
    if not marked and t>=78 then marked=true; snapshot('action') end
    if t>=duration-1 then
        done=true
        snapshot('final')
        bus:close()
        service:close()
        if polling then polling.close() end
        if worker then worker.close() end
        print('COPIES/errors',copies,errors+(mapped and 1 or 0))
        print('MAX map pair us',maxWindow)
        print('ASSIST writes/max body us',assisted,maxAssist)
        print('IRQ count/max running ms/max terminal ms',irqCount,maxRun,maxEnd)
        print('IRQ unmasked entries/seconds/peak running pairs/total running pairs',
            irqMasks,irqSeconds,irqPeak,irqPairs)
        print('OWNER CAPTURE COMPLETE')
        machine:exit()
    end
end)

-- Host-only timing for the matching paged driver and stock EOU Clock.
-- Observe the actual packet decrement separately from the player's tick.
-- A gap in callback timestamps alone cannot distinguish a rest from a
-- missing clock. All taps observe instruction fetches and return nil.
return function(out,cpu,mem,regs,byte,word,now,taps,symbols,serviceEntry)
    local clock=word(0xad)-0x42
    assert(word(clock)==0x87cd and word(clock+2)==517 and
        word(clock+514)==0x972b and byte(clock+516)==0x38 and
        word(clock+0x61)==0xed84 and word(clock+0x75)==0xad9f and
        word(clock+0xd2)==0xad9f and word(clock+0xd4)==0x26,'Clock identity')
    local log=assert(io.open(out..'/poll.csv','w'))
    log:write('time,remaining,pending,polls,dispatch_us,deadline,source\n')
    local packets={}
    local start,remaining,pending
    local polls=0
    local function hook(offset,fn)
        local pc=clock+offset
        taps[#taps+1]=mem:install_read_tap(pc,pc,'poll'..offset,function(a)
            if (regs:read(1)&1)==0 and cpu.state.PC.value==a+1 then fn() end
        end)
    end
    hook(0x42,function() start=now(); remaining=nil; polls=0 end)
    hook(0x61,function()
        -- Clock is about to store the decremented count or its reload.
        local x=cpu.state.X.value
        local base=packets[x]
        if base and serviceEntry()==base+symbols.OPL_Call and
           byte(base+symbols.OPL_Data+symbols.State)==1 then
            remaining=word(x)
            pending=byte(x+4)&1
            assert(word(x+2)==1 and (byte(x+4)&0x80)~=0,'VIRQ reload changed')
        end
    end)
    hook(0xd2,function() polls=polls+1 end)
    hook(0x75,function()
        if remaining then
            log:write(string.format('%.9f,%d,%d,%d,%.3f,,clock\n',
                start,remaining,pending,polls,(now()-start)*1e6))
        end
    end)
    local function watch(base,driverHook)
        packets[base+symbols.OPL_Data+symbols.Packet]=base
        if symbols.OPL_ArmQuiet then
            driverHook('OPL_ArmQuiet',function(u)
                assert(u==base+symbols.OPL_Data and (cpu.state.CC.value&0x50)==0x50)
                local source=byte(u+symbols.Deferred)==0 and 'irq' or 'assist'
                log:write(string.format('%.9f,,,,,%d,%s\n',now(),word(cpu.state.X.value),source))
            end)
        end
    end
    return {watch=watch,close=function() log:close() end}
end

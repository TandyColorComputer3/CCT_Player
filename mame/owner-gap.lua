-- Host-only trace around CLEAR in the stock EOU widget workload.
-- Never read $FF92 ourselves. A guest read acknowledges pending sources.
return function(out,item,mem,regs,byte,word,now)
    local zone=item(':gime','m_logical_scanline_zone')
    local line=item(':gime','m_physical_scanline')
    local irq=item(':gime','m_irq')
    local cc=item(':maincpu','m_cc')
    local pc=item(':maincpu','m_pc.w')
    local cpu=manager.machine.devices[':maincpu']
    local halt=item(':maincpu','m_input.m_curstate')
    local log
    local taps={}
    local function record(kind,data)
        if not log then return end
        log:write(string.format('%.9f,%s,%d,%d,%d,%02x,%02x,%02x,%02x,%02x,%02x,%d,%04x,%d\n',
            now(),kind,data,zone:read(0),line:read(0),irq:read(0),
            regs:read(0),regs:read(2),regs:read(8),regs:read(9),cc:read(0)&0x50,
            halt:read(66),pc:read(0),regs:read(1)&1))
    end
    -- Identify the live Clock via D.VIRQ before using listing offsets.
    local base=word(0xad)-0x42
    assert(word(base)==0x87cd and word(base+2)==517 and
        word(base+514)==0x972b and byte(base+516)==0x38 and
        word(base+0x21)==0xff92 and word(base+0x75)==0xad9f and
        word(base+0x77)==0xb2 and word(base+0x79)==0x0a2e and
        word(base+0xd2)==0xad9f and word(base+0xd4)==0x26,'Clock identity')
    log=assert(io.open(out..'/gap.csv','w'))
    log:write('time,event,value,zone,line,pending,init0,enable,mode,res,mask,halt,pc,task\n')
    record('clock',base)
    -- Match nested calls by system stack address. D.Tick is updated
    -- after keyboard handling, so it cannot timestamp VIRQ dispatch.
    local hooks={[0x42]='virq',[0x75]='alt',[0x79]='back',[0xd2]='poll',[0xd6]='polled'}
    for offset,name in pairs(hooks) do
        local addr=base+offset
        taps[#taps+1]=mem:install_read_tap(addr,addr,name,function(a)
            if (regs:read(1)&1)==0 and pc:read(0)==a+1 then
                record(name,cpu.state.S.value)
            end
        end)
    end
    taps[#taps+1]=mem:install_read_tap(0xff92,0xff92,'ack',function(a,d)
        record('ack',d)
    end)
    for _,addr in ipairs({0xff90,0xff92,0xff98,0xff99}) do
        taps[#taps+1]=mem:install_write_tap(addr,addr,'video'..addr,function(a,d)
            record(string.format('%04x',a),d)
            -- Verify GrfDrv ($4000 in task 1) and STD >$FF98 in
            -- the live mapping before attributing the mode switch.
            if a==0xff99 then
                local ram=item(':ram','m_pointer')
                local page=item(':gime','m_mmu'):read(10)*8192
                local function bytes(off,count)
                    local s=''
                    for i=off,off+count-1 do s=s..string.char(ram:read(page+i)) end
                    return s
                end
                if (regs:read(1)&1)==1 and pc:read(0)==0x470a and
                   bytes(0,4)=='\x87\xcd\x1f\xe7' and
                   bytes(8164,3)=='\x19\x92\x09' and
                   bytes(0x707,3)=='\xfd\xff\x98' then
                    record('grfdrv',0x707)
                end
            end
        end)
    end
    taps[#taps+1]=mem:install_write_tap(0x2e,0x2e,'tick',function(a,d)
        if (regs:read(1)&1)==0 and pc:read(0)==base+0x7b then record('tick',d) end
    end)
    local function sample()
        local last,previous,maximum=now(),nil,0
        local finish=last+1
        repeat
            local t=now()
            maximum=math.max(maximum,t-last)
            last=t
            local z=zone:read(0)
            if z~=previous then record('zone',z); previous=z end
            assert(emu.wait(.000010))
        until now()>=finish
        record('max_ns',math.floor(maximum*1e9+.5))
        for _,tap in ipairs(taps) do tap:remove() end
        log:close()
        log=nil
    end
    local ok,err=coroutine.resume(coroutine.create(sample))
    assert(ok,err)
    return {record=record}
end

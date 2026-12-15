-- Host-only observation of the paged worker. Match the installed driver
-- and its owner before correlating a status snapshot with a user F$Sleep.
return function(out,file,cpu,mem,regs,ram,byte,word,now,taps,symbols,serviceEntry)
    local worker=file('cctopl')
    local listing=file('cctopl.lst')
    local log=assert(io.open(out..'/worker.csv','w'))
    log:write('time,pid,event,state,count,deferred,remaining,x\n')
    local function emit(u,event)
        log:write(string.format('%.9f,%d,%s,%d,%d,%d,%d,%d\n',now(),byte(word(0x50)),
            event,byte(u+symbols.State),word(u+symbols.Count),byte(u+symbols.Deferred),
            word(u+symbols.Packet),cpu.state.X.value))
    end
    local verified={}
    local function watch(base,hook)
        local u=base+symbols.OPL_Data
        verified[u]=base+symbols.OPL_Call
        -- StoreY sees the masked state/count snapshot. A separate tap
        -- counts explicit drain assistance, excluding help during append.
        hook('StoreY',function(data)
            assert(data==u and (cpu.state.CC.value&0x50)==0x50)
            emit(u,byte(u+symbols.Sealed)==0 and 'full' or 'drain')
        end)
        hook('OPL_Call',function(frame)
            if byte(frame+2)==0x8c and word(u+symbols.OPL_Process)==word(0x50) then
                emit(u,'assist')
            end
        end)
    end
    local function userFetch(label,event,opcode)
        local offset=tonumber(assert(listing:match('%[ G%] '..label..'%s+(%x+)')),16)
        assert(worker:sub(offset+1,offset+#opcode)==opcode,label)
        for slot=0,7 do
            local start=slot*8192
            local pc=start+offset
            taps[#taps+1]=mem:install_read_tap(pc,pc,label,function(a)
                if (regs:read(1)&1)==0 or cpu.state.PC.value~=a+1 then return end
                local desc=word(0x50)
                local entry=serviceEntry()
                local u=entry-symbols.OPL_Call+symbols.OPL_Data
                if verified[u]~=entry or word(u+symbols.OPL_Process)~=desc or word(desc+17)~=start then return end
                local page=word(desc+64+slot*2)*8192
                for _,i in ipairs({1,2,3,4,#worker-2,#worker-1,#worker}) do
                    assert(ram:read(page+i-1)==worker:byte(i),'worker identity')
                end
                emit(u,event)
            end)
        end
    end
    -- Elapsed time from each poll entry to the sleep instruction
    -- includes preemption. The failed append and sleep are outside it.
    userFetch('PSG_QUEUE_STATUS','retry_entry','\xa6')
    userFetch('PSG_QUEUE_DRAIN','drain_entry','\x6d')
    userFetch('PSG_QUEUE_RETRY_SLEEP','retry_sleep','\x10\x3f\x0a')
    userFetch('PSG_QUEUE_DRAIN_SLEEP','drain_sleep','\x10\x3f\x0a')
    return {watch=watch,close=function() log:close() end}
end

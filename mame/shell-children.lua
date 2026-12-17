-- Read-only fragment for the Level II owner-probe.lua snapshot(name).
-- Insert just inside snapshot. processes() requires a mapped module
-- header, so it misses exited children still waiting for F$Wait.
-- D.PrcDBT points at the PID-to-descriptor page table. Validate P$ID
-- before recording P$PID, P$SID, P$CID, P$State (Dead bit) and P$DATImg.
do
    local file = assert(io.open(out .. '/' .. name .. '.csv', 'w'))
    file:write('pid,parent,sibling,child,page,state,dead,dat\n')
    for id = 1,63 do
        local d = byte(word(0x48) + id) * 256
        if d > 0 and byte(d) == id then
            local dat = {}
            for j = 0,7 do
                dat[#dat+1] = string.format('%04x', word(d + 64 + j*2))
            end
            local state = byte(d + 12)
            file:write(string.format('%d,%d,%d,%d,%02x,%02x,%d,%s\n',
                id, byte(d+1), byte(d+2), byte(d+3), d//256,
                state, state & 1, table.concat(dat)))
        end
    end
    file:close()
end

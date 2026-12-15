-- Disposable-media test; set MEGAMINI_EVIDENCE to an existing output directory.
local out=assert(os.getenv("MEGAMINI_EVIDENCE"), "set MEGAMINI_EVIDENCE")
local m=manager.machine
local mem=m.devices[':maincpu'].spaces['program']
local file=assert(io.open(out..'/bus.csv','w'))
file:write('time,kind,address,value\n')
local taps={}
local function log(kind,a,d)
 if m.time:as_double()>=55 then file:write(string.format('%.6f,%s,%04x,%02x\n',m.time:as_double(),kind,a,d)) end
end
local function install()
 taps[#taps+1]=mem:install_write_tap(0xff50,0xff54,'opl_write',function(a,d) log('write',a,d) end)
taps[#taps+1]=mem:install_read_tap(0xff50,0xff50,'opl_status',function(a,d) log('status',a,d) end)
taps[#taps+1]=mem:install_read_tap(0xff54,0xff54,'opl_reset',function(a,d) log('reset',a,d) end)
taps[#taps+1]=mem:install_write_tap(0xff7f,0xff7f,'mpi_select',function(a,d) log('mpi',a,d) end)
end
local function command(t) print(string.format('%.2f COMMAND %s',m.time:as_double(),t));m.natkeyboard:post_coded(t..'{ENTER}') end
local function snap(name) m.screens[':screen']:snapshot(out..'/'..name..'.png'); print(string.format('%.2f SNAP %s',m.time:as_double(),name)) end
local steps={
 {3,function() m.natkeyboard.in_use=true; command('DOS') end},
 {48,function() command('dir /d1') end},
 {55,function() install() end},
 {58,function() command('/d1/cctplay -l 0 /d1/opl3.vgm') end},
 {75,function() snap('original');command('load /d1/clockpack') end},
 {85,function() command('/d1/cctopl -l 0 /d1/sust3.vgm') end},
 {105,function() snap('bank0');command('/d1/cctopl -l 0 /d1/sust3b.vgm') end},
 {125,function() snap('bank1');command('dir /d1') end},
 {135,function() snap('end'); file:close(); m:exit() end},
}
local i=1
emu.register_frame_done(function() local s=steps[i]; if s and m.time:as_double()>=s[1] then s[2]();i=i+1 end end)

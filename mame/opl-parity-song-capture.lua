-- Dedicated private-media MAME run. Observe bus only; guest receives commands.
local out=assert(os.getenv('PARITY_CAPTURE_DIR'))
local track=os.getenv('PARITY_TRACK') or '/d1/parity.vgm'
local stop=tonumber(os.getenv('PARITY_STOP') or '90')
local m=manager.machine
local space=m.devices[':maincpu'].spaces.program
local f=assert(io.open(out..'/bus.csv','w'))
f:write('time,kind,address,value\n')
local taps={}
local function log(kind,a,v)
 f:write(string.format('%.9f,%s,%04x,%02x\n',m.time:as_double(),kind,a,v))
end
local boot,attached,loaded,played,done=false,false,false,false,false
emu.register_frame_done(function()
 local t=m.time:as_double()
 if not boot and t>=3 then boot=true;m.natkeyboard.in_use=true;m.natkeyboard:post_coded('DOS{ENTER}') end
 if not attached and t>=40 then
  attached=true
  taps[#taps+1]=space:install_write_tap(0xff7f,0xff7f,'parity-select',function(a,v) log('mpi',a,v) end)
  taps[#taps+1]=space:install_write_tap(0xff50,0xff53,'parity-opl',function(a,v) log('write',a,v) end)
 end
 if not loaded and t>=45 then
  loaded=true
  m.natkeyboard:post_coded('load /d1/clockpack{ENTER}')
 end
 if not played and t>=52 then
  played=true
  m.natkeyboard.in_use=true
  m.natkeyboard:post_coded('/d1/cctopl -l 0 '..track..'{ENTER}')
 end
 if not done and t>=stop then
  done=true
  m.screens[':screen']:snapshot(out..'/final.png')
  f:close()
  print('PARITY CAPTURE COMPLETE')
  m:exit()
 end
end)

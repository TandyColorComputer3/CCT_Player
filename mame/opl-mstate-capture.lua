-- Private disks only; exercise the same reports and foreground player as user.
local m=manager.machine
local dir=assert(os.getenv('MSTATE_DIR'))
local steps={
 {3,'DOS'},
 {50,'/d1/mstate >/d1/before.txt'},
 {78,os.getenv('MSTATE_CONTROL')=='1' and 'echo SNAPSHOT-CONTROL' or '/d1/cctopl -l 0 /d1/parity.vgm'},
 {120,'/d1/mstate >/d1/after.txt'},
}
local i=1
emu.register_frame_done(function()
 local t=m.time:as_double()
 local x=steps[i]
 if x and t>=x[1] then
  m.natkeyboard.in_use=true;m.natkeyboard:post_coded(x[2]..'{ENTER}')
  print(string.format('%.3f COMMAND %s',t,x[2]));i=i+1
 end
 if t>=155 then
  m.screens[':screen']:snapshot(dir..'/final.png')
  print('MSTATE GUEST RUN FINISHED')
  m:exit()
 end
end)

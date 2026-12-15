local frame = 0
emu.register_frame_done(function()
 frame = frame + 1
 local p = manager.machine.devices[':maincpu'].spaces['program']
 if frame == 5 then
  p:write_u8(0xff90, 0x04)
  p:write_u8(0xff7f, 0x34)
  print(string.format('MEGAMINI select=%02x', p:read_u8(0xff7f)))
  p:write_u8(0xff54, 0)
  local function w(r,v) p:write_u8(0xff50,r); p:write_u8(0xff51,v) end
  w(4,0x60); w(4,0x80)
  print(string.format('MEGAMINI status_initial=%02x', p:read_u8(0xff50)))
  w(2,0xff); w(4,1)
 elseif frame == 8 then
  print(string.format('MEGAMINI status_timer=%02x', p:read_u8(0xff50)))
  p:write_u8(0xff54,0)
  print(string.format('MEGAMINI status_reset=%02x', p:read_u8(0xff50)))
  p:write_u8(0xff7f,0x3f); p:write_u8(0xff42,4)
  print(string.format('MEGAMINI extended=%02x', p:read_u8(0xff42)))
  p:write_u8(0xff7f,0x33)
  print(string.format('MEGAMINI restored=%02x', p:read_u8(0xff7f)))
  manager.machine:exit()
 end
end)

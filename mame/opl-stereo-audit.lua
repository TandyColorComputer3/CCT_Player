-- Host bus stimulus for WAV analysis; no disks or guest code are required.
local m=manager.machine
local p=m.devices[':maincpu'].spaces.program
local f=0
local function w(bank,r,v)
 local port=0xff50+2*bank
 p:write_u8(port,r);p:write_u8(port+1,v)
end
local function voice(bank,pan)
 for _,pair in ipairs({{0x20,1},{0x23,0x21},{0x40,0x3f},{0x43,0x18},{0x60,0xf2},{0x63,0xf2},{0x80,0x77},{0x83,4},{0xc0,pan},{0xa0,0x98},{0xb0,0x31}}) do w(bank,pair[1],pair[2]) end
end
emu.register_frame_done(function()
 f=f+1
 if f==120 then
  p:write_u8(0xff90,4);p:write_u8(0xff7f,0x34);p:write_u8(0xff54,0)
  w(1,5,1);voice(0,0x10)
 elseif f==180 then
  p:write_u8(0xff90,4);p:write_u8(0xff7f,0x34);p:write_u8(0xff54,0)
  w(1,5,1);voice(1,0x20)
 elseif f==240 then
  p:write_u8(0xff90,4);p:write_u8(0xff7f,0x34);p:write_u8(0xff54,0)
 elseif f==270 then m:exit() end
end)

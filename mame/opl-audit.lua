-- Host-injected bus tests; bare machine only, never mount writable media.
local m=manager.machine
local p=m.devices[':maincpu'].spaces.program
local f=0
local function select(n) p:write_u8(0xff7f,0x30+n) end
local function write(bank,reg,value)
 local port=0xff50+bank*2
 p:write_u8(port,reg);p:write_u8(port+1,value)
end
local function expect(label,value,expected)
 print(string.format('%s %s got=%02x expected=%02x',value==expected and 'PASS' or 'FAIL',label,value,expected))
end
emu.register_frame_done(function()
 f=f+1
 if f==5 then
  p:write_u8(0xff90,4);select(4);p:write_u8(0xff54,0)
  select(5);write(0,2,0xff);write(0,4,1)
 elseif f==6 then
  p:write_u8(0xff90,4); select(4);expect('wrong-slot writes leave timer stopped',p:read_u8(0xff50)&0xe0,0)
  write(0,2,0xff);write(0,4,1)
 elseif f==8 then
  p:write_u8(0xff90,4); select(4)
  expect('slot-5 timer expires',p:read_u8(0xff50)&0xe0,0xc0)
  select(5);p:write_u8(0xff54,0);select(4)
  expect('wrong-slot reset ignored',p:read_u8(0xff50)&0xe0,0xc0)
  p:read_u8(0xff54)
  expect('slot-5 read resets timer',p:read_u8(0xff50)&0xe0,0)
  p:write_u8(0xff7f,0x3f);p:write_u8(0xff42,4)
  expect('extended register roundtrip',p:read_u8(0xff42),4)
  for n=0,15 do
   select(n)
   expect(string.format('SCS selector %d readback',n),p:read_u8(0xff7f),0x30+n)
  end
  select(3)
  m:exit()
 end
end)

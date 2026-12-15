-- Host-injected, bare-machine test for the separately built Phase 13 mask
-- register scaffold. No disks and no guest OS. It does not test IRQ routing.
local m=manager.machine;local p=m.devices[':maincpu'].spaces.program
local done=false;local failures=0;local tests=0
local function expect(name,got,want)
 tests=tests+1
 if got~=want then failures=failures+1;print(string.format('FAIL %s got=%02x expected=%02x',name,got,want)) end
end
local function slot(n) p:write_u8(0xff7f,0x30+n) end
emu.register_frame_done(function()
 if done then return end;done=true
 p:write_u8(0xff90,4);slot(15)
 expect('experimental assumed reset mask',p:read_u8(0xff40),0)
 p:write_u8(0xff42,0x05)
 for i=0,255 do
  p:write_u8(0xff40,i)
  expect('mask roundtrip '..i,p:read_u8(0xff40),i)
  expect('feature register independent '..i,p:read_u8(0xff42),0x05)
 end
 p:write_u8(0xff40,0x5a)
 slot(4);p:write_u8(0xff40,0xa5)
 slot(15);expect('OPL slot does not alter mask',p:read_u8(0xff40),0x5a)
 p:write_u8(0xff40,0)
 print(string.format('MASK SCAFFOLD tests=%d failures=%d',tests,failures))
 if failures==0 then print('MASK SCAFFOLD PASS') else print('MASK SCAFFOLD FAIL') end
 print('NOT TESTED: timer, FF41 status, enhanced CART/FIRQ routing, save-state, physical hardware')
 m:exit()
end)

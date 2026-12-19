return function(on)
 on(112,'@before')
 on(114,'/h1/cctplay /h1/list.m3u')
 on(125,'!b')
 on(127,'!{LEFT}')
 on(134,'@root')
 for i=1,6 do on(134+i*2,'!{DOWN}') end
 on(148,'@scrolled')
 for i=1,6 do on(148+i*2,'!{UP}') end
 on(162,'@up')
 on(167,'@idle')
 on(169,'!q')
 on(173,'@after')
end

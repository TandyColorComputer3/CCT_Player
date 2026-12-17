return function(on)
 on(112,'@before')
 on(114,'load /h1/diskstress')
 on(120,'diskstress /h1/huge &')
 for i=0,7 do
  on(132+43*i,'/h1/cctplay /h1/single &')
  on(162+43*i,"@dead"..i)
  on(164+43*i,"W")
  on(170+43*i,'@end'..i)
 end
 on(550,"W")
 on(565,'unlink diskstress')
 on(580,'dir /h1')
 on(590,'@settled')
 on(595,'/h1/cctplay /h1/single')
 on(608,'@replay')
end

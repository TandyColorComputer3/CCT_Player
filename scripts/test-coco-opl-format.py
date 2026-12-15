#!/usr/bin/env python3
import struct,unittest,zlib
from coco_opl_format import B,H,MAX_BLOCK,NO_LOOP,decode,encode

def song(events=None,loop=NO_LOOP,loop_sample=0,total=200000):
 return {'clock':14318180,'total':total,'events':events or [],'loop_index':loop,'loop_sample':loop_sample}

def repair_block(data):
 p=H.size+4;length=struct.unpack_from('>H',data,p+6)[0]
 struct.pack_into('>I',data,p+length-4,zlib.crc32(data[p:p+length-4]))

class FormatTests(unittest.TestCase):
 def test_lossless_banks_large_delta_groups_and_same_sample_loop(self):
  ev=[(0,i&1,i&255,(i*7)&255) for i in range(230)]+[(100000,1,255,255),(100001,0,0,0)]
  s=song(ev,loop=70,loop_sample=0);result=decode(encode(s))
  for k in ('events','clock','total','loop_index','loop_sample'):self.assertEqual(result[k],s[k])
  self.assertGreater(result['blocks'],2)
 def test_empty_track_and_trailing_silence(self):
  self.assertEqual(decode(encode(song(total=500)))['total'],500)
 def test_crc_truncation_and_trailing_data(self):
  raw=encode(song([(0,0,0x20,7)]))
  for bad in (raw[:-1],raw+b'x',raw[:5]+bytes([raw[5]^1])+raw[6:]):
   with self.assertRaises(ValueError):decode(bad)
  bad=bytearray(raw);bad[H.size+4+B.size+3]^=1
  with self.assertRaises(ValueError):decode(bad)
 def test_invalid_group_even_with_valid_crc(self):
  bad=bytearray(encode(song([(0,0,0x20,7)])))
  bad[H.size+4+B.size+2]=0;repair_block(bad)
  with self.assertRaises(ValueError):decode(bad)
 def test_bank_padding_even_with_valid_crc(self):
  bad=bytearray(encode(song([(0,0,0x20,7)])))
  bad[H.size+4+B.size+3]|=1;repair_block(bad)
  with self.assertRaises(ValueError):decode(bad)
 def test_out_of_order_and_invalid_loop(self):
  with self.assertRaises(ValueError):encode(song([(2,0,0,0),(1,0,0,0)]))
  with self.assertRaises(ValueError):encode(song([(10,0,0,0)],loop=0,loop_sample=11))
 def test_block_length_is_bounded(self):
  raw=encode(song([(0,i&1,i&255,i&255) for i in range(700)]))
  pos=H.size+4
  while pos<len(raw):
   size=struct.unpack_from('>H',raw,pos+6)[0];self.assertLessEqual(size,MAX_BLOCK);pos+=size
  self.assertEqual(pos,len(raw))
if __name__=='__main__':unittest.main()

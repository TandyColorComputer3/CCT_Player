#!/usr/bin/env python3
"""Host-only C12 OPL3 v1 codec. Never removes or reorders hardware writes.

All multibyte integers are big endian. Each bounded block has CRC32 and is
independently decodable. The track header preserves terminal and loop times.
This is experimental; no 6309 decoder or production integration exists.
"""
import struct
import zlib
from pathlib import Path

# magic/version/chip/flags/maxblock/rate/clock/total/count/loop-index/
# loop-sample/blocks, followed by CRC32 of all preceding header bytes.
H=struct.Struct('>4sBBBBIIQIIQI')
B=struct.Struct('>2sIHHQ')
MAGIC=b'C12!'; BMAGIC=b'B1'; MAX_BLOCK=240; NO_LOOP=0xffffffff

def parse_vgm(path):
    raw=Path(path).read_bytes()
    if len(raw)<0x60 or raw[:4]!=b'Vgm ':raise ValueError('not a supported VGM')
    version=struct.unpack_from('<I',raw,8)[0]
    dataoff=struct.unpack_from('<I',raw,0x34)[0] if version>=0x150 else 0
    pos=0x34+dataoff if dataoff else 0x40
    opl2=struct.unpack_from('<I',raw,0x50)[0]
    clock=struct.unpack_from('<I',raw,0x5c)[0]
    if opl2 or not clock or clock&0xc0000000:raise ValueError('requires one YMF262')
    looprel=struct.unpack_from('<I',raw,0x1c)[0]
    looppos=0x1c+looprel if looprel else None
    loopindex=NO_LOOP;loopsample=0;found=False;sample=0;events=[]
    while pos<len(raw):
        if pos==looppos:
            if found:raise ValueError('duplicate loop target')
            found=True;loopindex=len(events);loopsample=sample
        cmd=raw[pos];pos+=1
        if cmd in (0x5e,0x5f):
            if pos+2>len(raw):raise ValueError('truncated write')
            events.append((sample,cmd-0x5e,raw[pos],raw[pos+1]));pos+=2
        elif cmd==0x61:
            if pos+2>len(raw):raise ValueError('truncated wait')
            sample+=struct.unpack_from('<H',raw,pos)[0];pos+=2
        elif cmd==0x62:sample+=735
        elif cmd==0x63:sample+=882
        elif 0x70<=cmd<=0x7f:sample+=cmd-0x6f
        elif cmd==0x66:
            if looppos is not None and not found:raise ValueError('loop not on command boundary')
            return dict(clock=clock,total=sample,events=events,loop_index=loopindex,loop_sample=loopsample,
                        source_total=struct.unpack_from('<I',raw,0x18)[0],raw_bytes=len(raw))
        else:raise ValueError(f'unsupported command {cmd:02x} at {pos-1:x}')
    raise ValueError('missing end')

def encode(song):
    ev=song['events'];blocks=[];i=0;prev=-1
    while i<len(ev):
        base=ev[i][0];prior=base;payload=bytearray();count=0
        while i<len(ev):
            sample=ev[i][0]
            if sample<prior or sample<0 or sample>song['total']:raise ValueError('event time')
            if sample-prior>65535:break
            end=i
            # 18 header + 4 CRC + group 3 + bank mask + 2/event <= 240.
            while end<len(ev) and ev[end][0]==sample and end-i<255:
                n=end-i+1
                if B.size+len(payload)+3+(n+7)//8+2*n+4>MAX_BLOCK:break
                t,bank,reg,val=ev[end]
                if bank not in (0,1) or not(0<=reg<=255 and 0<=val<=255):raise ValueError('event field')
                end+=1
            n=end-i
            if not n:break
            payload.extend(struct.pack('>HB',sample-prior,n));mask=bytearray((n+7)//8)
            for j,(_,bank,_,_) in enumerate(ev[i:end]):mask[j//8]|=bank<<(7-j%8)
            payload.extend(mask)
            for _,_,reg,val in ev[i:end]:payload.extend((reg,val))
            count+=n;i=end;prior=sample
        if not count:raise ValueError('cannot encode block')
        h=B.pack(BMAGIC,len(blocks),B.size+len(payload)+4,count,base)
        body=h+payload;blocks.append(body+struct.pack('>I',zlib.crc32(body)))
        if base<prev:raise ValueError('bad order')
        prev=base
    loop=song['loop_index'];ls=song['loop_sample'];total=song['total']
    if loop!=NO_LOOP and (not 0<=loop<=len(ev) or not 0<=ls<=total or (loop<len(ev) and ev[loop][0]<ls) or (loop and ev[loop-1][0]>ls)):
        raise ValueError('invalid loop marker')
    if not 0<song['clock']<=0x3fffffff or not 0<=total<=0xffffffffffffffff or len(ev)>=NO_LOOP:raise ValueError('header range')
    flags=int(loop!=NO_LOOP)
    h=H.pack(MAGIC,1,1,flags,MAX_BLOCK,44100,song['clock'],total,len(ev),loop,ls,len(blocks))
    return h+struct.pack('>I',zlib.crc32(h))+b''.join(blocks)

def decode(raw):
    if len(raw)<H.size+4:raise ValueError('truncated header')
    h=raw[:H.size]
    if zlib.crc32(h)!=struct.unpack_from('>I',raw,H.size)[0]:raise ValueError('header CRC')
    magic,version,chip,flags,limit,rate,clock,total,count,loop,ls,nblocks=H.unpack(h)
    if magic!=MAGIC or version!=1 or chip!=1 or flags&~1 or limit!=MAX_BLOCK or rate!=44100 or not 0<clock<=0x3fffffff:raise ValueError('unsupported header')
    if bool(flags&1)!=(loop!=NO_LOOP) or (loop==NO_LOOP and ls!=0):raise ValueError('loop flags')
    out=[];pos=H.size+4;last=-1
    for expected in range(nblocks):
        if pos+B.size+4>len(raw):raise ValueError('truncated block')
        magic,seq,length,n,base=B.unpack_from(raw,pos)
        if magic!=BMAGIC or seq!=expected or not B.size+4<length<=limit or pos+length>len(raw) or not n:raise ValueError('block header')
        end=pos+length;body=raw[pos:end-4]
        if zlib.crc32(body)!=struct.unpack_from('>I',raw,end-4)[0]:raise ValueError('block CRC')
        k=pos+B.size;t=base;seen=0;first=True
        if t<last or t>total:raise ValueError('block order')
        while k<end-4:
            if k+3>end-4:raise ValueError('group header')
            delta,num=struct.unpack_from('>HB',raw,k);k+=3
            if not num or (first and delta):raise ValueError('group count/delta')
            t+=delta;masklen=(num+7)//8
            if t>total or k+masklen+2*num>end-4:raise ValueError('group bounds')
            masks=raw[k:k+masklen];k+=masklen
            if num%8 and masks[-1] & ((1<<(8-num%8))-1):raise ValueError('bank padding')
            for j in range(num):
                out.append((t,(masks[j//8]>>(7-j%8))&1,raw[k],raw[k+1]));k+=2
            seen+=num;first=False
        if k!=end-4 or seen!=n:raise ValueError('block count')
        last=t;pos=end
    if pos!=len(raw) or len(out)!=count:raise ValueError('file length/count')
    if loop!=NO_LOOP and (loop>count or ls>total or (loop<count and out[loop][0]<ls) or (loop and out[loop-1][0]>ls)):raise ValueError('loop marker')
    return dict(clock=clock,total=total,events=out,loop_index=loop,loop_sample=ls,blocks=nblocks)

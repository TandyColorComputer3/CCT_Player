#!/usr/bin/env python3
"""Check the dedicated stereo channels of opl-stereo-audit.lua's MAME WAV."""
import math
import struct
import sys
import wave

with wave.open(sys.argv[1], 'rb') as source:
    channels = source.getnchannels()
    rate = source.getframerate()
    if channels != 5 or source.getsampwidth() != 2:
        raise SystemExit('Expected five-channel 16-bit PCM from this CoCo configuration')
    def rms_at(seconds):
        source.setpos(int(seconds * rate))
        raw = source.readframes(rate // 4)
        samples = struct.unpack('<%dh' % (len(raw) // 2), raw)
        return tuple(math.sqrt(sum(v*v for v in samples[i::channels]) / (len(samples)//channels)) for i in (3, 4))
    left = rms_at(2.2)
    right = rms_at(3.2)
    silent = rms_at(4.2)
    checks = [('bank 0 left only', left[0] > 10 and left[1] < 1, left),
              ('bank 1 right only', right[1] > 10 and right[0] < 1, right),
              ('reset silence', max(silent) < 1, silent)]
    for label, ok, values in checks:
        print(f'{"PASS" if ok else "FAIL"} {label}: left={values[0]:.2f} right={values[1]:.2f}')
    if not all(ok for _,ok,_ in checks):
        raise SystemExit(1)

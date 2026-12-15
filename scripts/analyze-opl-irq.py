#!/usr/bin/env python3
"""Validate OPL trace-only MAME output; this cannot establish audible OPL3."""
import argparse
import json
import struct
import statistics
from pathlib import Path

RELEASE = (0x80, 0x83, 0x81, 0x84, 0x82, 0x85,
           0x88, 0x8b, 0x89, 0x8c, 0x8a, 0x8d,
           0x90, 0x93, 0x91, 0x94, 0x92, 0x95)
MUTE = ([(bank, reg, 0x0f) for reg in RELEASE for bank in (0, 1)]
        + [(0, 0xbd, 0)]
        + [(bank, reg, 0) for reg in range(0xb0, 0xb9) for bank in (0, 1)])


def decode(path):
    source = Path(path).read_bytes()
    if source[:4] == b'Vgm ':
        version = struct.unpack_from('<I', source, 8)[0]
        off = struct.unpack_from('<I', source, 0x34)[0] if version >= 0x150 else 0
        pos = 0x34 + off if off else 0x40
        opl2 = struct.unpack_from('<I', source, 0x50)[0]
        opl3 = struct.unpack_from('<I', source, 0x5c)[0]
        if bool(opl2) == bool(opl3) or (opl2 | opl3) & 0x40000000:
            raise ValueError('requires exactly one non-dual OPL clock')
        mode = 0 if opl2 else 1
    else:
        if len(source) < 6657 or source[34] not in (1, 2):
            raise ValueError('not an OPL CCT')
        pos = 6656
        mode = 1 if source[34] == 1 else 0
    samples = 0
    writes = []
    while pos < len(source):
        cmd = source[pos]
        pos += 1
        if cmd in (0x5a, 0x5e, 0x5f, 0xaa):
            if pos + 2 > len(source):
                raise ValueError('truncated OPL pair')
            reg, value = source[pos:pos + 2]
            writes.append((int(cmd in (0x5f, 0xaa)), reg, value, samples))
            pos += 2
        elif cmd == 0x61:
            samples += struct.unpack_from('<H', source, pos)[0]
            pos += 2
        elif cmd == 0x62:
            samples += 735
        elif cmd == 0x63:
            samples += 882
        elif 0x70 <= cmd <= 0x7f:
            samples += cmd - 0x6f
        elif cmd == 0x66:
            return mode, writes, samples
        else:
            raise ValueError(f'unsupported fixture command ${cmd:02x} at ${pos-1:x}')
    raise ValueError('missing end command')


def analyze(source, capture):
    mode, expected, samples = decode(source)
    data = json.loads(Path(capture).read_text())
    assert data['droppedEvents'] == 0, 'host event overflow'
    events = [e for e in data['events'] if e['kind'] == 'opl-write']
    actual = [(e['bank'], e['reg'], e['value']) for e in events]
    prefix = MUTE + [(1, 4, 0), (1, 5, mode)]
    assert actual[:len(prefix)] == prefix, 'startup mute/mode mismatch'
    first = len(prefix)
    want = [w[:3] for w in expected]
    assert actual[first:first + len(want)] == want, 'source OPL writes differ'
    tail = actual[first + len(want):]
    assert tail and len(tail) % len(MUTE) == 0, 'missing terminal mute'
    assert tail == MUTE * (len(tail) // len(MUTE)), 'mute sequence differs'
    assert data['final']['polls'] == [] and data['final']['virqs'] == [], 'IRQ still registered'
    music = events[first:first + len(want)]
    lateness = [(e['seconds'] - music[0]['seconds']) - (w[3] - expected[0][3]) / 44100
                for e, w in zip(music, expected)]
    result = dict(source_writes=len(want), observed_writes=len(events),
                ordered=True, mode='OPL3' if mode else 'OPL2',
                mute_groups=1 + len(tail)//len(MUTE),
                expected_seconds=samples/44100,
                first_to_terminal_seconds=events[first+len(want)]['seconds']-music[0]['seconds'],
                max_lateness_ms=max(lateness)*1000,
                irq_detached=True)
    bus = [e for e in data['events'] if e['kind'] in
           ('opl-write', 'mpi-write', 'opl-port', 'opl-reset')]
    if any(e['kind'] == 'opl-port' for e in bus):
        assert [e['kind'] for e in bus[:3]] == [
            'mpi-write', 'opl-reset', 'mpi-write'
        ], 'missing startup initial clear'
        reset_select, reset, reset_restore = bus[:3]
        assert reset['address'] == 0xff54
        assert reset_select['data'] & 15 == 4
        assert reset_select['data'] & 240 == reset_restore['data'] & 240
        bus = bus[3:]
        assert not any(e['kind'] == 'opl-reset' for e in bus), 'unexpected extra reset'
        assert len(bus) == len(events) * 5, 'missing bus transaction'
        gaps = []
        selections = []
        for i in range(0, len(bus), 5):
            write, select, address, value, restore = bus[i:i+5]
            assert [e['kind'] for e in bus[i:i+5]] == [
                'opl-write', 'mpi-write', 'opl-port', 'opl-port', 'mpi-write'
            ], f'interleaved transaction {i//5}'
            assert select['data'] & 15 == 4 and select['data'] & 240 == restore['data'] & 240
            assert address['address'] == 0xff50 + 2*write['bank']
            assert value['address'] == address['address'] + 1
            assert (address['data'], value['data']) == (write['reg'], write['value'])
            gaps.append((value['seconds'] - address['seconds']) * 1e6)
            selections.append((restore['seconds'] - select['seconds']) * 1e6)
        result.update(initial_clear=True, bus_pairs=len(events),
                      bus_bytes=2*len(events),
                      min_address_data_gap_us=min(gaps),
                      median_mpi_select_us=statistics.median(selections),
                      max_mpi_select_us=max(selections))
    return result


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('source')
    p.add_argument('capture')
    a = p.parse_args()
    print(json.dumps(analyze(a.source, a.capture), indent=2))

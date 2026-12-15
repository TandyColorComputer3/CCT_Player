"""Generate deterministic bus traffic for the MAME lifetime probe."""
import argparse
from pathlib import Path
from struct import pack, pack_into


def vgm(opl, body, samples=5400 * 735):
    header = bytearray(256)
    header[:4] = b'Vgm '
    pack_into('<I', header, 4, 252 + len(body))
    pack_into('<I', header, 8, 0x151)
    pack_into('<I', header, 0x18, samples)
    pack_into('<I', header, 0x34, len(header) - 0x34)
    if opl:
        pack_into('<I', header, 0x5c, 14_318_180)
    else:
        pack_into('<I', header, 12, 4_000_000)
    return header + body


def fixture(opl):
    # Six writes each NTSC tick test ordering, refill and wrap. These set
    # attenuation repeatedly without key-on. They cannot test audible timing.
    pair = bytes.fromhex('5e 40 3f 5f 40 3f' if opl else '50 9f 50 bf')
    body = (pair * 3 + b'\x62') * 5400 + b'\x66'
    return vgm(opl, body)


def dense_fixture():
    # Silent bank-one bursts cross cache and 1,600-record bank boundaries.
    # Finish with 25 writes and EOF at one timestamp to exercise the
    # combined cost of IRQ output and the 55-pair terminal mute.
    body = bytearray()
    for group in range(541):
        for i in range(61 if group < 540 else 25):
            body.extend((0x5f, 0x40 + i % 6, (i + group) % 64))
        if group < 540:
            body.extend(b'\x62' * 10)
    body.append(0x66)
    return vgm(True, body)


def wrap_fixture(step=1):
    # Long waits force gap records. At 736 samples per tick the final
    # groups land at $FFFF, $0000 and $0001. A longer step checks that
    # one countdown can cross zero. Four writes share EOF.
    body = bytearray.fromhex("5e 40 3f")
    remaining = 65535 * 736
    while remaining:
        length = min(65535, remaining)
        body.extend(pack("<BH", 0x61, length))
        remaining -= length
    body.extend(bytes.fromhex("5e 41 3e"))
    body.extend(pack("<BH", 0x61, step * 736) + bytes.fromhex("5f 42 3d"))
    body.extend(pack("<BH", 0x61, 736) + bytes.fromhex("5f 43 3a") * 4)
    body.append(0x66)
    return vgm(True, body, samples=(65536 + step) * 736)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path, help='new fixture directory')
    args = parser.parse_args()
    args.output.mkdir(parents=True)
    for chip in ('opl', 'gmc'):
        (args.output / (chip + '.vgm')).write_bytes(fixture(chip == 'opl'))
    (args.output / 'dense.vgm').write_bytes(dense_fixture())
    (args.output / 'wrap.vgm').write_bytes(wrap_fixture())
    (args.output / 'cross.vgm').write_bytes(wrap_fixture(step=10))

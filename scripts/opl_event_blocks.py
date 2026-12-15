"""Host-only reference codec for bounded, independently validated OPL blocks.

No guest pointer, kernel interface, device or OS-9 module is implemented here.
Times are exact 44,100 Hz sample indices. Every block is self-contained and
at most 240 bytes; no private source music is embedded by this module.
"""
import struct

HEADER = struct.Struct('>2sIHHQ')  # magic, sequence, bytes, events, base sample
MAGIC = b'E6'
MAX_BLOCK = 240
MAX_SEQ = 0xffffffff


def encode(events, first_sequence=0, max_block=MAX_BLOCK):
    """Encode (sample, bank, register, value) tuples, preserving exact order."""
    if not 0 <= first_sequence <= MAX_SEQ:
        raise ValueError('sequence out of range')
    if not HEADER.size + 6 <= max_block <= MAX_BLOCK:
        raise ValueError('block size out of range')
    sequence = first_sequence
    index = 0
    previous_sample = -1
    while index < len(events):
        base = events[index][0]
        if not 0 <= base <= 0xffffffffffffffff or base < previous_sample:
            raise ValueError('sample order or range')
        payload = bytearray()
        count = 0
        prior = base
        while index < len(events):
            sample = events[index][0]
            if sample < prior or sample > 0xffffffffffffffff:
                raise ValueError('sample order or range')
            if sample-prior > 0xffff:
                break
            room = (max_block-HEADER.size-len(payload)-3)//3
            if room < 1:
                break
            start = index
            while index < len(events) and events[index][0] == sample and index-start < min(room, 255):
                _, bank, reg, value = events[index]
                if bank not in (0, 1) or not 0 <= reg <= 255 or not 0 <= value <= 255:
                    raise ValueError('invalid event')
                index += 1
            n = index-start
            payload.extend(struct.pack('>HB', sample-prior, n))
            for _, bank, reg, value in events[start:index]:
                payload.extend((bank, reg, value))
            count += n
            prior = sample
        if not count:
            raise ValueError('unencodable event')
        length = HEADER.size+len(payload)
        yield HEADER.pack(MAGIC, sequence, length, count, base) + payload
        previous_sample = prior
        sequence = (sequence+1) & MAX_SEQ


def decode(block):
    """Validate all bytes before returning sequence and decoded events."""
    if len(block) < HEADER.size or len(block) > MAX_BLOCK:
        raise ValueError('block length')
    magic, sequence, length, count, sample = HEADER.unpack_from(block)
    if magic != MAGIC or length != len(block) or count == 0:
        raise ValueError('header')
    out = []
    offset = HEADER.size
    first = True
    while offset < length:
        if offset+3 > length:
            raise ValueError('truncated group')
        delta, n = struct.unpack_from('>HB', block, offset)
        offset += 3
        if n == 0 or (first and delta != 0) or offset+3*n > length:
            raise ValueError('group bounds')
        sample += delta
        if sample > 0xffffffffffffffff:
            raise ValueError('timestamp overflow')
        for _ in range(n):
            bank, reg, value = block[offset:offset+3]
            if bank not in (0, 1):
                raise ValueError('bank')
            out.append((sample, bank, reg, value))
            offset += 3
        first = False
    if len(out) != count:
        raise ValueError('event count')
    return sequence, out


class BoundedBlockQueue:
    """Reference whole-block acceptance, not an OS-9 implementation."""
    def __init__(self, capacity, next_sequence=0):
        self.capacity = capacity
        self.next_sequence = next_sequence
        self.used = 0
        self.blocks = []
        self.last_sample = None

    def accept(self, blocks):
        accepted = 0
        for block in blocks:
            try:
                sequence, events = decode(block)
            except (ValueError, struct.error):
                return accepted, 'invalid'
            if sequence != self.next_sequence or (self.last_sample is not None and events[0][0] < self.last_sample):
                return accepted, 'invalid'
            if self.used + len(block) > self.capacity:
                return accepted, 'full'
            self.blocks.append(bytes(block))
            self.used += len(block)
            self.next_sequence = (sequence+1) & MAX_SEQ
            self.last_sample = events[-1][0]
            accepted += 1
        return accepted, 'ok'

    def pop(self):
        if not self.blocks:
            return None
        block = self.blocks.pop(0)
        self.used -= len(block)
        return block

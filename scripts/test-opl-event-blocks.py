#!/usr/bin/env python3
"""Behavioral tests for the host-only block format and partial acceptance."""
import unittest
from opl_event_blocks import BoundedBlockQueue, MAX_BLOCK, decode, encode


class BlockTests(unittest.TestCase):
    def test_roundtrip_bursts_and_large_silence(self):
        events = [(0, i & 1, i & 255, (i*3) & 255) for i in range(481)]
        events += [(100000, 1, 255, 12), (100001, 0, 0, 255)]
        blocks = list(encode(events, 0xfffffffe))
        self.assertTrue(all(len(block) <= MAX_BLOCK for block in blocks))
        self.assertEqual([e for b in blocks for e in decode(b)[1]], events)
        self.assertEqual([decode(b)[0] for b in blocks[:3]], [0xfffffffe, 0xffffffff, 0])

    def test_bounded_acceptance_and_retry(self):
        blocks = list(encode([(i, 0, i & 255, 9) for i in range(200)]))
        queue = BoundedBlockQueue(len(blocks[0]))
        self.assertEqual(queue.accept(blocks), (1, 'full'))
        self.assertEqual(queue.pop(), blocks[0])
        self.assertEqual(queue.accept(blocks[1:2]), (1, 'ok'))

    def test_corrupt_block_not_published(self):
        block = bytearray(next(encode([(10, 0, 3, 7)])))
        queue = BoundedBlockQueue(1000)
        block[-3] = 2
        self.assertEqual(queue.accept([block]), (0, 'invalid'))
        self.assertEqual(queue.used, 0)
        self.assertEqual(queue.blocks, [])

    def test_reject_sequence_and_timestamp_regression(self):
        a = next(encode([(10, 0, 1, 2)], 0))
        wrong_seq = next(encode([(11, 0, 1, 2)], 2))
        past = next(encode([(9, 0, 1, 2)], 1))
        queue = BoundedBlockQueue(1000)
        self.assertEqual(queue.accept([a]), (1, 'ok'))
        for block in (wrong_seq, past):
            self.assertEqual(queue.accept([block]), (0, 'invalid'))
        self.assertEqual(len(queue.blocks), 1)

    def test_prefix_count_on_later_corruption(self):
        blocks = list(encode([(i, 0, i & 255, 9) for i in range(100)]))
        broken = bytearray(blocks[1])
        broken[0] = 0
        queue = BoundedBlockQueue(1000)
        self.assertEqual(queue.accept([blocks[0], broken]), (1, 'invalid'))
        self.assertEqual(queue.blocks, [blocks[0]])


if __name__ == '__main__':
    unittest.main()

# CoCo-optimized OPL format feasibility — Phase 12

## Decision: B — useful packing; finer timing still needed

The experimental **C12 v1** losslessly preserves every original OPL register
write, exact 44,100 Hz sample timestamp, terminal duration and VGM loop
position in all 23 supplied DOOM tracks. Its files total 2,163,701 bytes,
16.90% smaller than the source VGM files (2,603,797 bytes including their
headers and metadata) and 45.66% smaller than a hypothetical five-byte-per-
write expansion (3,981,910 bytes, without complete timing metadata). C12
omits VGM tags and other metadata and is not a byte-for-byte VGM archive.
**No physical writes are removed:** 796,382 source writes remain 796,382.
The original event stream remains authoritative. Current 60 Hz burst limits and
producer starvation therefore remain; no new format has been integrated into
the production player, driver or MAME device.

The corpus contains 834 writes whose value equals the previously written
value of the same bank/register (0.105% of all writes), and zero immediately
consecutive identical bank/register/value writes. These are byte-state
observations, not proven redundancies. Uncertain writes—including mode, timer,
rhythm, key-on/off, reset-relevant and envelope-related writes—are all kept.
Even a hypothetical, **unimplemented and semantically unjustified** removal
of every such equality would not make the 12-write consumer meet the densest
1.5-second window: its 1,308 writes include 57 equal-value cases, leaving
1,251, versus at most 1,092 service slots in 91 endpoint-inclusive 60 Hz
opportunities. The 491-write opening burst in `07_On_th` has five such cases;
486 writes would still need 41 opportunities at 12 or 31 at 16. This is a
throughput bound, not proof that any of the writes can be discarded.

## Corpus results

Tracks are the 23 locally supplied files, not music committed to Git. Time
windows are half-open; event times are source 44,100 Hz samples. `Sim` is the
maximum number with one identical timestamp; the 10/100/500/1500 columns are
maximum event counts in windows of those lengths in milliseconds, not averages.
Bank counts are bank 0 / bank 1. Average rate uses the first-pass duration,
including end silence and excluding repeated loops. These data do not count
extra startup or terminal mute writes from an OS-9 driver.

| Track | Writes | Sim | 10 ms | 100 ms | 500 ms | 1.5 s | Avg/s | Bank 0 / 1 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 01_Title.vgm | 1,337 | 465 | 516 | 608 | 648 | 722 | 194.2 | 562 / 775 |
| 02_At_Do.vgm | 27,751 | 484 | 514 | 515 | 565 | 761 | 287.5 | 13,806 / 13,945 |
| 03_The_I.vgm | 42,477 | 479 | 481 | 491 | 491 | 931 | 269.7 | 22,018 / 20,459 |
| 04_Dark_.vgm | 38,558 | 459 | 459 | 459 | 520 | 685 | 141.7 | 19,421 / 19,137 |
| 05_Kitch.vgm | 43,112 | 482 | 499 | 500 | 561 | 806 | 249.2 | 21,419 / 21,693 |
| 06_Suspe.vgm | 16,143 | 455 | 455 | 455 | 514 | 631 | 93.5 | 7,943 / 8,200 |
| 07_On_th.vgm | 26,804 | 491 | 545 | 545 | 573 | 736 | 312.6 | 12,895 / 13,909 |
| 08_Demon.vgm | 26,724 | 457 | 457 | 457 | 457 | 679 | 176.7 | 13,417 / 13,307 |
| 09_Sign_.vgm | 29,711 | 468 | 468 | 468 | 469 | 727 | 194.7 | 14,885 / 14,826 |
| 10_Hidin.vgm | 50,249 | 485 | 487 | 487 | 551 | 853 | 356.9 | 25,104 / 25,145 |
| 11_I_Saw.vgm | 49,252 | 481 | 538 | 544 | 716 | 945 | 318.2 | 24,477 / 24,775 |
| 12_The_D.vgm | 42,468 | 445 | 445 | 445 | 477 | 772 | 273.1 | 21,534 / 20,934 |
| 13_Theyr.vgm | 18,169 | 477 | 477 | 477 | 478 | 511 | 71.9 | 8,528 / 9,641 |
| 14_Sinis.vgm | 29,720 | 462 | 462 | 462 | 492 | 552 | 166.6 | 15,300 / 14,420 |
| 15_Waltz.vgm | 17,880 | 459 | 459 | 461 | 521 | 641 | 169.2 | 9,053 / 8,827 |
| 16_Nobod.vgm | 62,279 | 288 | 314 | 332 | 392 | 976 | 349.0 | 30,947 / 31,332 |
| 17_Untit.vgm | 37,477 | 483 | 498 | 499 | 638 | 917 | 387.7 | 18,618 / 18,859 |
| 18_Donna.vgm | 38,670 | 470 | 470 | 473 | 561 | 912 | 324.6 | 19,060 / 19,610 |
| 19_Deep_.vgm | 38,442 | 455 | 455 | 457 | 547 | 776 | 314.0 | 19,050 / 19,392 |
| 20_Facin.vgm | 37,718 | 472 | 472 | 472 | 472 | 888 | 392.9 | 19,020 / 18,698 |
| 21_Inter.vgm | 67,083 | 482 | 530 | 552 | 786 | 1,308 | 330.9 | 33,366 / 33,717 |
| 22_The_E.vgm | 43,362 | 257 | 257 | 257 | 285 | 575 | 225.9 | 21,790 / 21,572 |
| 23_Sweet.vgm | 10,996 | 266 | 266 | 279 | 366 | 860 | 177.4 | 5,868 / 5,128 |

`Changed` means a different byte from the last observed write to that
register; `Equal` means the same byte, not a semantic audio classification.
First writes (unknown prior state) are excluded from both. Gaps are between
successive writes with a **positive** source-time gap; p50/p95/max are in
milliseconds, excluding zero-time burst members. They do not include initial
or terminal silence. VGM size includes metadata; C12 does not. Scalar size is
five bytes per source event if one attempted to expand the *whole* track,
not the allocation size of the existing rolling 240-record queue.

| Track | Changed | Equal | Positive gap p50 / p95 / max (ms) | VGM bytes | C12 bytes | Scalar bytes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 01_Title.vgm | 910 | 0 | 21.43 / 142.86 / 1714.15 | 4,679 | 3,737 | 6,685 |
| 02_At_Do.vgm | 27,276 | 48 | 14.29 / 92.86 / 142.86 | 94,252 | 80,192 | 138,755 |
| 03_The_I.vgm | 42,019 | 31 | 14.29 / 121.41 / 1257.03 | 144,660 | 123,542 | 212,385 |
| 04_Dark_.vgm | 38,079 | 52 | 78.57 / 128.57 / 128.57 | 125,277 | 103,705 | 192,790 |
| 05_Kitch.vgm | 42,630 | 55 | 35.71 / 135.71 / 1207.03 | 140,049 | 116,355 | 215,560 |
| 06_Suspe.vgm | 15,620 | 96 | 100.00 / 178.55 / 185.71 | 53,646 | 44,764 | 80,715 |
| 07_On_th.vgm | 26,334 | 43 | 57.14 / 142.83 / 192.86 | 85,369 | 69,704 | 134,020 |
| 08_Demon.vgm | 26,294 | 3 | 49.98 / 249.98 / 857.07 | 86,275 | 70,957 | 133,620 |
| 09_Sign_.vgm | 29,238 | 46 | 21.43 / 121.41 / 2028.39 | 100,824 | 84,586 | 148,555 |
| 10_Hidin.vgm | 49,782 | 40 | 42.83 / 135.69 / 200.00 | 159,081 | 129,938 | 251,245 |
| 11_I_Saw.vgm | 48,767 | 58 | 28.57 / 92.83 / 299.98 | 161,482 | 134,918 | 246,260 |
| 12_The_D.vgm | 41,984 | 57 | 21.43 / 128.57 / 128.57 | 138,313 | 115,088 | 212,340 |
| 13_Theyr.vgm | 17,709 | 33 | 185.71 / 564.24 / 1314.20 | 57,859 | 47,038 | 90,845 |
| 14_Sinis.vgm | 29,275 | 18 | 78.55 / 357.10 / 921.36 | 94,938 | 77,776 | 148,600 |
| 15_Waltz.vgm | 17,451 | 2 | 42.86 / 121.43 / 328.53 | 59,473 | 49,585 | 89,400 |
| 16_Nobod.vgm | 62,040 | 0 | 35.71 / 57.12 / 264.26 | 204,836 | 169,726 | 311,395 |
| 17_Untit.vgm | 37,011 | 39 | 14.29 / 92.86 / 192.86 | 122,731 | 102,280 | 187,385 |
| 18_Donna.vgm | 38,193 | 50 | 57.14 / 92.86 / 121.41 | 123,636 | 101,460 | 193,350 |
| 19_Deep_.vgm | 37,969 | 46 | 21.43 / 57.14 / 92.86 | 130,742 | 111,135 | 192,210 |
| 20_Facin.vgm | 37,237 | 54 | 21.43 / 78.57 / 2349.82 | 122,152 | 101,085 | 188,590 |
| 21_Inter.vgm | 66,599 | 57 | 14.29 / 114.29 / 321.41 | 217,432 | 180,322 | 335,415 |
| 22_The_E.vgm | 43,117 | 6 | 35.71 / 192.83 / 2749.77 | 139,073 | 114,556 | 216,810 |
| 23_Sweet.vgm | 10,757 | 0 | 21.43 / 171.41 / 4499.61 | 37,018 | 31,252 | 54,980 |

Across the corpus, 398,081 writes target bank 0 and 398,301 bank 1;
727,837 adjacent write pairs have no time gap. There are 9,257 first writes
and 786,291 byte changes. Maximums are 491 simultaneous writes and 545 in
10 ms (`07_On_th`), 608 in 100 ms (`01_Title`), and 786 in 500 ms / 1,308
in 1.5 s (`21_Inter`). The longest positive gap is 198,433 samples, about
4.500 s. Whole-track elapsed time is 3,325.630 s and mean C12 disk payload is
about 651 bytes/s across the corpus; this mean hides dense reads and does not
include OS-9 filesystem or producer scheduling cost.

## Format and conversion rules

`scripts/coco_opl_format.py` is a host reference, not an OS-9 driver. All
multibyte fields are **big endian**. Header is 48 bytes, offsets:

| Offset | Bytes | Meaning |
| ---: | ---: | --- |
| 0 | 4 | `C12!` magic |
| 4 | 1 | Version 1 |
| 5 | 1 | Chip 1 = one YMF262 |
| 6 | 1 | Bit 0 loop present; all other bits zero |
| 7 | 1 | Maximum block size, 240 |
| 8 | 4 | Timestamp rate, 44,100 Hz |
| 12 | 4 | Source YMF262 master clock |
| 16 | 8 | Terminal time in source samples, including trailing silence |
| 24 | 4 | Exact write count |
| 28 | 4 | Loop event index, or `FFFFFFFF` for no loop |
| 32 | 8 | Loop time in samples, zero when absent |
| 40 | 4 | Block count |
| 44 | 4 | CRC-32 of header bytes 0–43 |

Each block is independently bounded to **240 bytes including CRC**: `B1`
(two bytes), 32-bit sequence starting at zero, 16-bit total byte length,
16-bit event count, 64-bit absolute base sample, groups, then CRC-32 of the
preceding block bytes. Each group is unsigned 16-bit sample delta from the
preceding group, an 8-bit nonzero event count, a high-bit-first bank bitmap
(one bit per event, zero padding bits), then exact register/value byte pairs.
The first delta in each block is zero. A group or large delta is split into a
new block as necessary; ordering, including same-sample writes, is unchanged.
A 240-byte block can hold at most 101 writes in one group, before considering
any other groups. The decoder verifies header and per-block CRC, sequence,
length, time monotonicity, group count, bank padding, total count, exact EOF,
loop bounds and chip/version/rate before exposing the decoded host result.
CRC-32 detects ordinary corruption; it is not authentication.

At end of the declared blocks, hold until the terminal sample; stop, or for a
requested loop resume at the **event index and sample** in the header. Both
are necessary: e.g. `11_I_Saw.vgm` loops at sample 0 but event index 427,
inside its initial group of simultaneous writes. A future decoder must seek
and resume inside a block/group without replaying its earlier initialization.
The host checked the exact loop marker and rendered one additional loop for
all 21 looped tracks. Loop seeking cost on 6309 has not been measured.

The host parser deliberately supports the supplied non-dual YMF262 VGM
commands only: `$5E/$5F` writes, `$61/$62/$63/$70–$7F` waits and `$66`
end. It rejects unsupported commands and off-boundary loop targets rather
than guessing. It does not implement CCT, M3U, other chips, VGM metadata,
user-selected loop counts or a production playback interface. It retains
register numbers in full eight-bit form; only bank information is bit-packed.
Same-timestamp grouping and 16-bit deltas supply the compact run/time format.
A gap greater than 65,535 samples starts a new absolute-time block. No write
elimination, note reconstruction, timer reinterpretation or quantization is
performed. Future semantically lossy alternatives require separately proven
register rules and physical tests.

## Audio and event equivalence

Two independent YMF262 instances from the same MAME 0.289 `ymfm` source
rendered original and reconstructed streams at the chip core's native 49,715
samples/s with deterministic sample alignment and identical reset state. The
comparison uses the four raw core outputs and their stereo sums (0+2, 1+3),
before MAME's 0.5 routing gain. Every original event's timestamp, bank,
register and value is checked before rendering. The test does not simulate
physical bus spacing, external IRQ/timer behavior, MAME device timing,
resampling, analog output or user-perceived quality; there was no human
listening test. The two instances use the same model, so this is equivalence
of the lossless transformation in that model, not independent hardware proof.

* First pass: **23/23 bit-exact**, 165,333,704 stereo frames, 164,579,899
  nonzero stereo frames, zero differing stereo frames, zero differences on
  any of the four raw buses, and peak absolute difference zero.
* One additional loop: **21/21 bit-exact**, 323,421,018 total frames including
  first passes, 322,043,687 nonzero frames and zero differences. Two source
  tracks have no loop. Loop-expanded length and position were checked.
* Register-trace comparison matched all timed key-register, rhythm and
  timer/mode writes: 67,343 key-on-valued writes, 67,702 key-off-valued
  writes, 23 rhythm-register writes and 69 timer/mode writes. These counts
  describe register values, not acoustically detected note onsets/offsets;
  rhythm and timer side effects on real hardware remain unverified.
* Same samples mean no additional numerical waveform difference in this
  controlled render. Audible artifacts relative to real hardware or live
  NitrOS-9 scheduling were **NOT TESTED**.

| Track | First-pass frames | Nonzero frames | PCM result | One-loop result |
| --- | ---: | ---: | --- | --- |
| 01_Title.vgm | 342,293 | 342,292 | bit-exact | no loop |
| 02_At_Do.vgm | 4,798,153 | 4,699,325 | bit-exact | bit-exact |
| 03_The_I.vgm | 7,830,510 | 7,828,486 | bit-exact | bit-exact |
| 04_Dark_.vgm | 13,530,203 | 13,527,904 | bit-exact | bit-exact |
| 05_Kitch.vgm | 8,599,250 | 8,594,928 | bit-exact | bit-exact |
| 06_Suspe.vgm | 8,582,561 | 8,432,763 | bit-exact | bit-exact |
| 07_On_th.vgm | 4,263,408 | 4,263,066 | bit-exact | bit-exact |
| 08_Demon.vgm | 7,519,817 | 7,477,133 | bit-exact | bit-exact |
| 09_Sign_.vgm | 7,585,860 | 7,582,355 | bit-exact | bit-exact |
| 10_Hidin.vgm | 6,999,629 | 6,985,818 | bit-exact | bit-exact |
| 11_I_Saw.vgm | 7,694,514 | 7,692,070 | bit-exact | bit-exact |
| 12_The_D.vgm | 7,731,798 | 7,598,739 | bit-exact | bit-exact |
| 13_Theyr.vgm | 12,569,010 | 12,540,585 | bit-exact | bit-exact |
| 14_Sinis.vgm | 8,869,818 | 8,869,613 | bit-exact | bit-exact |
| 15_Waltz.vgm | 5,254,071 | 5,236,679 | bit-exact | bit-exact |
| 16_Nobod.vgm | 8,870,529 | 8,865,339 | bit-exact | bit-exact |
| 17_Untit.vgm | 4,805,609 | 4,805,093 | bit-exact | bit-exact |
| 18_Donna.vgm | 5,923,391 | 5,844,853 | bit-exact | bit-exact |
| 19_Deep_.vgm | 6,085,662 | 5,922,583 | bit-exact | bit-exact |
| 20_Facin.vgm | 4,772,231 | 4,771,643 | bit-exact | bit-exact |
| 21_Inter.vgm | 10,078,856 | 10,076,446 | bit-exact | bit-exact |
| 22_The_E.vgm | 9,544,464 | 9,540,239 | bit-exact | bit-exact |
| 23_Sweet.vgm | 3,082,067 | 3,081,947 | bit-exact | no loop |

## Memory, CPU and feasibility

* Peak 1.05-second source window (`21_Inter`): 1,081 writes = 5,405 bytes of
  five-byte scalar records; C12 is 2,755 bytes including its 48-byte track
  header, 2,707 bytes in 12 variable blocks, or 2,880 bytes for twelve fixed
  240-byte slots. The observed producer scheduling gap was approximately
  1.025–1.047 seconds; this window is an illustrative minimum horizon, not a
  guarantee against longer gaps or proof that the producer can fill it.
* Peak 1.5-second window: 1,308 writes = 6,540 scalar bytes; C12 is 3,341
  bytes with track header, 3,293 block bytes in 14 blocks, or 3,360 bytes in
  fourteen fixed 240-byte slots. The 3,341-byte count is for the densest
  *event-count* window, not a demonstrated maximum compressed size over every
  time window. Driver state, allocator granularity and transfer buffers add
  memory. The older Phase 6 variable grouping took 4,461 bytes for this same
  1.5-second window; the representations and header accounting differ.
* The existing scalar 240-record queue holds 1,200 event bytes and cannot
  contain 491 initial simultaneous writes. The Phase 7 rolling prototype has
  four **64-byte** slots and a different record format; it cannot accept C12
  blocks without a separately validated redesign. Packing disk bytes does not
  increase the capacity of either existing driver.
* OS-9 process address space is at most 64 KiB on **both** 512 KiB and 2 MiB
  machines. Eighteen full C12 tracks exceed 64 KiB even before code and stack;
  streaming is required. A few kilobytes of potential rolling storage may be
  numerically smaller than prior observed free-system-page runs, but a
  5,451-byte request previously failed because its chosen DAT block contained
  a module. No safe C12 allocation, mapping, low-memory policy or leak-free
  teardown has been established on either configuration. The 2 MiB machine's
  extra physical RAM does not enlarge one process's logical address space.
* The corpus has 9,065 C12 blocks averaging 87.85 events. If a future driver
  could accept exactly one complete block per system call with no retries,
  that would imply 9,065 calls instead of 796,382 scalar calls, a hypothetical
  98.86% call-count reduction. There is **no** C12 SetStat interface,
  publication protocol, retry/partial-acceptance measurement or 6309 decoder;
  call-count reduction is not a measured cycle saving. CRC, packing, decoding,
  seeks, disk traffic and occupancy will cost CPU.
* The earlier isolated 64-byte F$Move had 802-cycle median copy and a
  211-cycle mask-boundary span, with 3,403-cycle median whole copy-probe call.
  It did not transfer or decode C12. Extrapolating the 6309 kernel's three
  TFM cycles per added byte to a single contiguous 240-byte copy gives roughly
  739 cycles (~0.413 ms) for the analogous boundary span, **not a measurement
  or a safe IRQ budget**; DAT splits and all setup/validation add cost. A
  240-byte transport needs direct measurement before adoption.
* With 491 simultaneous writes, 12 writes/60 Hz require at least 41 service
  opportunities (~667 ms between first and last starts), and 16 require 31
  (~500 ms). Lossless packing removes none of them. Phase 9's measured 12/24
  replay had ~668/~335 ms last-write delay. A 16-write consumer's timing and
  system fairness remain subject to the earlier experiments; C12 does not
  establish a valid IRQ budget or a practical full-track player.

## Reproduction and source identities

Set a local corpus directory containing the 23 VGM files, and a local MAME
0.289 `ymfm/src` directory. Generated music-containing data and traces must
stay in ignored `build/phase12/` or private temporary storage, never Git.
For example, with MAME and its writable disks stopped:

```sh
python3 scripts/analyze-phase12-corpus.py "$VGM_DIR"/*.vgm --out build/phase12/corpus > build/phase12/corpus-summary.json
YMFM_SRC="$MAME_SOURCE/3rdparty/ymfm/src" bash scripts/build-phase12-audio.sh
python3 scripts/run-phase12-audio.py "$VGM_DIR"/*.vgm --c12-dir build/phase12/corpus --renderer build/phase12/ymfm-compare > build/phase12/audio-final.jsonl
python3 scripts/run-phase12-audio.py "$VGM_DIR"/*.vgm --c12-dir build/phase12/corpus --renderer build/phase12/ymfm-compare --one-loop > build/phase12/audio-loop.jsonl
python3 scripts/analyze-phase12-notes.py "$VGM_DIR"/*.vgm --c12-dir build/phase12/corpus > build/phase12/notes.jsonl
python3 scripts/test-coco-opl-format.py
```

For one file, `python3 scripts/phase12-convert.py convert <source.vgm>
<new-output.c12>` refuses to overwrite an existing output, and `inspect`
validates a C12. The comparison ran against MAME upstream commit
`f34f02505e32c1993c6a782b6814232cbfc74e36`'s bundled ymfm, compiled with
Apple clang 17.0.0 `-O3 -std=c++17`. C12 codec SHA-256 is
`0da3c54e1ef76c44b880312991d263e8fbf7112c0b26ac454aeb5d1e0c8589b6`;
comparator source SHA-256
`d3ff8bf25d395aef32ab7193fdc8ebca21f3563c9363916f1c16d93d19da1812`;
`ymfm_opl.cpp` SHA-256
`20bd5e3685527de46c97dffbb94a3dac2036d9dd50d3f302144b249f6053330f`.
Complete compiled-source hashes are in ignored `build/phase12/SHA256SUMS`.

Source VGM identities:

| Track | SHA-256 |
| --- | --- |
| 01_Title.vgm | `241060dc4ac0bf03e39758829fe25f3f5622145a06b32724451bdb0715cd76fd` |
| 02_At_Do.vgm | `915176f25be1fb1f78c2caa613fe509e7fd52976439c5412ae5ccc0d1b971f6e` |
| 03_The_I.vgm | `601c83652b950d8f2978baef35b8fb7db1aba8d5d2e30decd2535dccf56adb16` |
| 04_Dark_.vgm | `07daee82902f0586f9ff76576311a06f2c762ef3e1caf41d34ab7d1dd03627f1` |
| 05_Kitch.vgm | `cb8b7b1df363829bb3c362e6343be314d1f48df1d489ba8449ca7f3cec44dde0` |
| 06_Suspe.vgm | `c883b1d1ff419298786330c59d8a21f9a1b0f2399b77407c1a21260ef3145cd0` |
| 07_On_th.vgm | `e99fa613217c31653c4131474a224026a8f1aedd05fe94f75376a8ce9c25b3a6` |
| 08_Demon.vgm | `15f82e7a9ac98dfcf414fd143077d96d9ae16bc3a67fc06af2bd041fe373e2ce` |
| 09_Sign_.vgm | `1998deaee0d6812717f8d21a7e08fc0070cde4413524c8b43de9d486e1d45cbd` |
| 10_Hidin.vgm | `bcabf99dc12d7feabd64f06ffcb0441d35b4758e914bedf7d886d92eec57517b` |
| 11_I_Saw.vgm | `2498665e2660e4dadeab123cebdae5edef8f6a88e0126dcde3fb7951079c4b98` |
| 12_The_D.vgm | `fdbdf8e4a6285b1bc48b602d462c302011623a33a31c4bf2728def85de29f45c` |
| 13_Theyr.vgm | `872bde1ffa3b5da9740856188d296057e7cfc06a4091b8c65d10e985645ad805` |
| 14_Sinis.vgm | `28af80da7cd9c0027bdcdeaebc5c42a0df20ef233b203637b28ac18aa05bd0c3` |
| 15_Waltz.vgm | `71f9f6891a449dd597c89835113ebfd0d72e50f560c41d50d7b8111b10ab63fe` |
| 16_Nobod.vgm | `f97bc508cc2db52edf42d392f8ed771e30692256e4922b89cb8c2879dfdd87cb` |
| 17_Untit.vgm | `6db6d0d986b8426bc035975274e4f03a2692ea5f0b70623c224b68efa927e47c` |
| 18_Donna.vgm | `b19a7248fbca666e094af5e47b2556685c1053df81b1c75caadea88c6cbf2b4e` |
| 19_Deep_.vgm | `a03044dfe8c6a65cd93ca88686c3eca369c5791993698aee4abc2b011a60d711` |
| 20_Facin.vgm | `f49289831cc57ec9045ecbc6730008b5a54711b5efa426024399f1cbc9d49073` |
| 21_Inter.vgm | `6f7336343acd54de38fd95376c0aa64211df9cbdd8cf91316a658ab20bfb3e72` |
| 22_The_E.vgm | `6553493ab795acd96ee372b0ea6c7197d440f6529b82d4ef54b48054535d4ce2` |
| 23_Sweet.vgm | `cf823f7803c06e615f721bde3a63c6fca76f8d41060c458b683f2512f52d5646` |

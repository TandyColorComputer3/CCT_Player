# How cctplay keeps time while OS-9 works

Todd Wallace's three command loops still read the music. The change is
when a register write reaches the chip.

```text
Before    read command → write chip → count CPU cycles → repeat

Now       cctplay    read command → add up sample waits → queue writes
                                                             ↓
          OS-9 Clock → CCTSound IRQ → take due writes → select, write, restore
```

If Shell spends a second reading the disk, a cycle counter in cctplay
still owes the whole wait when it gets the CPU back. An already queued
key-off can run on time even while Shell has the CPU.

## Build and try it without changing the boot disk

From the source directory, with LWASM and ToolShed on the host, run

```sh
sh build.sh
os9 ident build/cctplay build/cctsound
```

Copy **both** build outputs in binary mode to the same OS-9 execution
directory and set execute permission. The original repository binary
is unchanged. For a temporary test put the two files and the song on
`/h1`. In a fresh Shell run

```text
chx /h1
cctplay /h1/split.vgm
```

The example below makes that song. Use your usual execution directory
for normal use. [CCT_OPEN_SOUND](cct_os9.asm#L1739) loads `cctsound`
on demand. It contains a driver and the [/cctq descriptor](cctq.asm).
Bundling the driver with the larger program required a second system
mapping and returned error 237 on stock EOU. The separate file keeps
one player command. No manual preload, Startup edit or OS9Boot change
is needed. To roll back, let playback finish, exit the test Shell and
use the original executable.

## Follow one block

Start at `VGM_LOADER_NEXT_BLOCK` in [cct_os9.asm](cct_os9.asm). The VGM
loader knows how many bytes are left. `CCT_LOADER_REQUEST_NEXT_BLOCK`
asks for 8 KiB and accepts a short final read. Both call `CCT_READ_BLOCK`.

```text
Before    VGM full block    VGM last block    CCT block
          separate code     separate code     separate code

Now       VGM full block    VGM last block    CCT block
                    \             |             /
                          CCT_READ_BLOCK
              allocate -> map -> read -> unmap
```

There are two things to keep track of. The **physical block number**
goes into `vgmBlockMap` as soon as `F$AllRAM` succeeds. The **address in U**
from `F$MapBlk` is temporary. For example, when OS-9 returns `$A000`,
save it in `mappedBase` and give that address to `F$ClrBlk`, even
if the read fails. The song bytes remain in RAM for playback.

At `$E000` a full block would include the I/O area. Hold that mapping
just long enough to request a lower address for the same block. Only
this path clears `$E000`. A leftover flag could otherwise unmap part of
the program itself.

`EXIT_DEALLOCATE_RAM` returns the physical blocks. A load error stops
the playlist. If OS-9 rejects an unmap, the player leaves that block
allocated to avoid handing another process memory that is still mapped.

## Follow one command during playback

1. `VGM_YM2149_CMD_START_DATA_LOOP` calls `CCT_MAP_SONG`. The list in X
   supplies the physical block and Y starts at offset zero. On a repeat,
   Y holds the loop offset within that block.
2. `VGM_YM2149_CMD_CHIP` reads a register number into A. If Y reaches
   `vgmBufferEndPtr`, `VGM_GET_RAM_BLOCK` maps the next block without
   losing A. The last block ends at its actual byte count.
3. With the value in B, `CCT_WRITE_PSG` passes the pair to
   [CCT_QUEUE](cct_os9.asm#L1581). Each [five-byte record](cct.d) holds
   a deadline, an operation, a register and a value. The PSG, GMC and
   both OPL banks share this path.
4. [VGM_YM2149_WAIT_SAMPLES](cct_os9.asm#L1415) calls
   [CCT_WAIT_SAMPLES](cct_os9.asm#L1520). At 60 Hz, 400 plus 335 samples
   make one nominal tick. The NTSC CoCo clock actually takes about 736
   samples per tick. After 400 samples a write rounds up to tick 1.
   After another 335 the total is 735 and the next write also goes to
   tick 1, in order. One more sample completes the tick. Only the
   deadline rounds up. Rounding the waits would take two ticks.
5. [Borrow](cctsound.asm#L308) lends the player one 8 KiB block at a
   time. The player unmaps it before [Publish](cctsound.asm#L336)
   hands it to the clock. Playback starts at the end marker or after
   24 full blocks. The price of disk tolerance is more startup time
   and up to 192 KiB of ordinary RAM in addition to the song.
6. [IRQ](cctsound.asm#L394) checks the head deadline. If it is five
   ticks away, Clock counts down five ticks on our private packet.
   [Copy](cctsound.asm#L480) fetches eight records at a time, restoring
   system slot 5 before using the stack. [WriteChip](cctsound.asm#L528)
   returns the live MPI selection after each write so a floppy can use
   its slot. A late burst continues in order on the next tick.

## Who stops the music?

[CCT_FINISH](cct_os9.asm#L1676) waits for the last rest and the driver's
mute before advancing the playlist. BREAK or an external `S$Intrpt`
cancels the remaining music. The driver silences the chip and restores
the audio bit and any saved PSG control. The player releases the song
blocks. [Close](cctsound.asm#L198) releases the queue and the final
detach removes the timer and poll entry. A second player gets error
250 before it can reset the chip. An empty running queue mutes and
reports error 246. In the exceptional case of a failed unmap, the
associated block stays allocated to prevent unsafe reuse.

On EOU, keyboard BREAK can leave a character for Shell. Only on
`S$Abort` does the exit path check the keyboard and read one byte if
exactly one is ready. Use `S$Intrpt` for an external stop to skip this.
The process must stay alive during playback. Running with `&` gives
Shell the prompt. Exiting a separate interface is still future work.

## Timing and limits

In patched Mega Mini MAME 0.289 on NTSC HD6309, 2 MiB and stock EOU
1.0.1, another process opened a file, read 256 bytes and closed it
920 times without sleeping. Measured from the first register write to
mute, a 40.884 s OPL2 test took 40.886 s. All 520 writes arrived in
order. The 40 half-second key presses lasted 483–499 ms.

The same workload with 61 simultaneous OPL3 writes every sixth of a
second delivered all 32,965 writes. A 90 s track took 90.017 s.
Individual writes were up to 67 ms late relative to the first write.
A 17-record budget kept the measured IRQ body under 2.7 ms during
that run. Raising it can delay other devices. Clock cannot recover
ticks lost while interrupts are blocked. Disk activity can still delay
starting a song, responding to BREAK or refilling a long track.

Physical hardware, GShell with both widgets on this build, PAL timing,
6809 and 512 KiB remain unverified. Check real disk and MPI operation,
note spacing, quiet stops and immediate restart before release.

## Try a command split across two blocks

This optional Python example creates a two-note CoCoPSG test. The first
8,190 one-sample waits leave room for the command and register number.
The mixer value `$3E` is the first byte of the next block.

```python
from pathlib import Path
from struct import pack_into

data = b"\x70" * 8190
data += bytes.fromhex("A0 07 3E A0 00 C8 A0 01 00 A0 08 0C 61 22 56")
data += bytes.fromhex("A0 00 FA 61 22 56 A0 08 00 66")
header = bytearray(128)
pack_into("<4sII", header, 0, b"Vgm ", 124 + len(data), 0x151)
pack_into("<I", header, 0x18, 8190 + 44100)
pack_into("<I", header, 0x34, 128 - 0x34)
pack_into("<IB", header, 0x74, 2000000, 0x10)
Path("build/split.vgm").write_bytes(header + data)
```

With a CoCoPSG in slot 2, run the command above twice. Each run should
play a higher note, then a lower one, fall silent and return to Shell.
This exercises `VGM_GET_RAM_BLOCK` between a register and its value.
For a longer test, use a familiar song with a steady beat, put both
executables in your usual execution directory and play it with `&`.
Run `dir /h1` repeatedly. Listen for stretched beats or held notes.
Then try foreground BREAK and replay. Check that Shell accepts the
next command and that no sound carries into the new track.

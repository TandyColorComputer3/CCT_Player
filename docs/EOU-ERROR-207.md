# Error 207 while playing music on the EOU desktop

**PASS for the directory test in MAME. FAIL under continuous reads.**
The [research patch](../tools/cct-eou-207.patch) applies to local
contribution commit `2af51fd`. Keep that baseline intact while investigating
the refill regression. The [earlier results](EOU-QUEUE-REFILLS.md) describe
the unmodified build. No changes to the boot, music formats, queue size,
17-write interrupt limit or scheduling priority were needed to run DIR.

## The missing page

Start ordinary `gshell` on stock EOU 1.0.1. Open Calculator and Calendar,
switch to Shell and run the following with a 41-second test song. Keep
both widgets open. Run the first two listings during music, then the last
listing and the short replay after the first song finishes.

```text
/h1/cctplay /h1/long &
dir /h1
dir /h1
dir /h1
/h1/cctplay /h1/single
```

On 2af51fd the system had 205 free physical blocks during playback.
The issue was fitting a request in the 64 KiB system address space.
The driver occupied the only whole slot available for more system data.
Shell used the last two usable pages to launch DIR. Its first 256-byte
request then returned 207 on both attempts.

In the candidate, follow `CCT_OPEN_SOUND` into `Install` in
`cctinstall.inc`. The player closes the installer path while holding its
own load link. A one-page entry uses OS-9's temporary user extension
`$7E`. It asks for 32 contiguous pages and immediately returns the upper
27. `F$Move` copies playback code into the retained area before the
clock starts. Requesting only five pages had placed the code above
slot 1. Widgets opened later then occupied that slot and blocked the
next driver link with 237. Keeping playback low avoids that failure.

`CCT_FreeSound` calls `Release` on exit. This design adds a responsibility
to the player. A forced kill can bypass cleanup because IOMan no longer
owns a live sound path. Use BREAK or `S$Intrpt`. Forced termination and
failure during removal require further testing. A simultaneous second
launch returned 237 without disturbing the current track. That is a
different case from starting again after exit.

## Results on December 16, 2026

Patched Mega Mini MAME 0.289, NTSC HD6309, 2 MiB, EmuDsk.
Measurements use emulated time and ordered chip writes. Physical CoCo
and audible assessment are **NOT RUN** for this candidate.

| Check | Result |
|---|---|
| Three fresh boots with both widgets open first | PASS, six in-song listings, three post-song listings and three replays |
| OPL2 from first write to mute | PASS, 520 writes in order, 40.885630 s against 40.884354 s expected |
| Launch music before opening GShell and both widgets | PASS, completion and restart with both widgets still open |
| Signal stop on the desktop, foreground BREAK in separate Shell suite | PASS, mute and short restart after both |
| VGM, CCT, M3U and chip suite | PASS for the same 26,760 bus operations as the baseline up to BREAK |
| Startup, OS9Boot and 63EMU.DSK | PASS, byte-identical before and after |
| Settled system and physical allocation maps, service, IRQ/VIRQ and DAT tables | PASS after the post-song command and replay |
| Six-minute OPL3, ordinary GShell, no competing disk job | PASS, 131,860 writes in 359.998 s |
| Same song with direct launch of 3,200 continuous open/read/close cycles | PASS for launching and finishing the reads. FAIL for music, error 246 at 218.365 s |
| Matched control using `ex gshell` and preloaded disk job | 2af51fd PASS, 131,860 writes. Candidate FAIL, 80,000 writes. Both completed all 3,200 reads |

The direct test used `/h1/diskstress /h1/huge` after playback began.
The matched runs used the same song, disk program, staging order and
command schedule. During reads the baseline published 58 refill blocks
while the candidate published 25 before starvation. Another staging
order also ran dry. The precise scheduling cause is unresolved. Compare
when the producer next runs after each publication before changing
timing or queue capacity.

## Rebuild and inspect

Run from the research checkout with the local contribution commit present.
Use a new output directory. Roll back by using the unpatched pair of
modules on a fresh boot. Never mix player and driver versions.

```sh
out=$(sh scripts/build-eou-checkpoint.sh 207)
os9 ident "$out/build/cctplay" "$out/build/cctsound"
```

The player grew from 8,749 to 8,773 bytes with 1,962 bytes of process
data unchanged. The driver grew from 1,259 to 1,552 bytes. SCF uses
29 bytes during installation. Playback holds one entry page plus five
pages for 1,111 bytes of code and 91 bytes of data. The 38-byte
descriptor is unchanged. The rebuilt pair matched the tested bytes.

The [local report](../build/contrib-207/REPORT.html) includes source,
screenshots, allocation logs and refill comparisons. Generated evidence
and emulator media stay outside Git.

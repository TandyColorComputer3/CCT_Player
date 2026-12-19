# FINISH26 · Return to Shell during playback

In the `finish` research build, **Q then F** closes the panel and
returns the foreground Shell while the current song plays. The next
playlist item is skipped. **Q then S** stops now and waits for cleanup.
The old prompt advertised Esc, but on the physical CoCo it aborted playback.
Use [STAY26](EOU-STAY.md) for **B Back**. Starting with `&` still skips the panel.

## Try it on the CoCo

**Physical report.** General operation worked, but Esc at Q stopped playback. Cold boot stock EOU with
[FINISH26.DSK](../build/finish/FINISH26.DSK) on `/h1`. Leave GShell,
Calculator and Calendar open. Use a foreground Shell.

```text
chx /h1
cctplay /h1/demo.m3u
```

1. During Solo, press Q then F. Expect the cursor and prompt to return
   while Solo continues. Run `dir /h1` in **that same Shell**.
2. Listen for Solo to end normally. Pairs should stay silent. Look for
   stray messages, lost keystrokes or a stuck note.
3. Once silent, run `cctplay /h1/Music/Dense.vgm`. Check B and folder
   navigation, then return with B. Q then S should stop and release sound.
4. Restart Dense. Try Q then F and another directory listing. Note any
   delay between pressing F and getting a usable prompt.

A second player can get **237** while the first owns sound. Wait for
silence before replay. There is no panel to recall after F. Repeats
already in the queue can still sound. A long queue can hold more than
one iteration. Physical timing under CoCoSDC load, terminal closure,
forced process death and low-memory machines remain open.

## Rebuild and roll back

```sh
out=$(sh scripts/build-eou-checkpoint.sh finish)
echo "$out"
os9 ident "$out/build/cctplay" "$out/build/cctsound"
shasum -a 256 "$out/build/cctplay" "$out/build/cctsound"
```

Read MULTITASKING.md in the printed directory. Use both files from
the [same build](EOU-CHECKPOINT.md). The install request changed to
$90, with $91 for adoption. To roll back, finish playback and use
`panel` (STEADY26) on a fresh boot. All changes are in the player
and its companion. The default builder still produces handoff.

## Follow the ownership change

- [CCT_Launch](../tools/cctlifetime.inc) runs only after the existing
  foreground and terminal checks. It forks the same reentrant module
  with a private prefix and the original command tail (up to 255 bytes
  including CR). The child parses the options and opens the files.
  The launcher waits in F$Wait and forwards cancellation. Background
  and redirected jobs keep the one-process path.
- [Request in cctinstall.inc](../tools/cct-eou-lifetime.patch) checks
  the kernel's parent ID against the installed owner before changing
  the owner descriptor. No caller supplies the target PID. This happens
  before probing the chip or starting a queue. Releasing and reloading
  the driver in the child failed with 237 during a live disk transfer.
  Loading once avoided that second mapping. Until adoption, a failed
  fork or rejected adoption leaves cleanup with the launcher.
- [CCT_DetachShell](../tools/cctlifetime.inc) runs after cursor restore
  and directory close. It closes the worker's standard paths and signals
  its current parent. The waiting launcher exits. The worker keeps its
  own files, mappings, decoder and clock until the usual shutdown. It
  suppresses completion output. If notification fails, the launcher can
  remain waiting until the end. An external forced kill bypasses normal
  cleanup and is outside this test.
- The new process has its own descriptor, task and 6,494-byte data
  request. The player grew by 210 code bytes and two data bytes from
  STEADY26. The service page holds 253 bytes. Load keeps the allocation
  on the stack until F$Move succeeds, leaving room for the owner check.
  The resident 1,184-byte Playback section matched STEADY26 byte for
  byte. Its 96 bytes of data still fill the same five pages.

## MAME evidence

**PASS** on patched Mega Mini MAME 0.289, HD6309, 2 MiB, NTSC, with
GShell, Calculator and Calendar open. Disposable media retained the
stock boot helper, startup and OS9Boot. [Saved checks](eou-finish-checks.txt)
cover the captures. Process timings measure the F handler to the first
observed launcher exit. Key delivery and screen painting can add time.

| Foreground playlist | Launcher exit | Writes after exit | Queue blocks published after exit |
| --- | ---: | ---: | ---: |
| Short, already queued | 0.025 s | 326 of 520 | 0 |
| Six minutes, disk reader running first | 1.426 s | 110,632 of 131,860 | 47 |

The [loaded Shell](../build/finish/load2/during.png) ran DIR with
almost five minutes left. The ordered register trace, successful
replay and restored service, interrupt and memory snapshots establish
continued playback and teardown. On the [exact disk](../build/finish/demo/during.png),
DIR ran during Solo and sampled OPL audio remained nonzero after F.
The player skipped Pairs and left the [prompt](../build/finish/demo/finished.png)
alone. These are emulator observations.

- The unchanged 15-key Browse schedule initially failed. The first
  key preceded playback. Grouping up to 16 adjacent $62 waits in the
  current mapped block reduced measured fill from 106.831 to 94.536 s.
  The same 24 blocks and fractional deadline calculation remain.
  STEADY26 filled in 82.200 s, so **startup is still slower under
  sustained reads**. All 15 keys then passed, peak frame time 1.865 s.
- The twelve-minute run delivered 263,720 writes through 141 refills.
  Peak callback 2.868 ms. The disk-first finish run recovered from
  two initial 207 responses. No queue starvation occurred.
- An endless 90-second loop ended after two passes already in progress
  or queued. A competing launch got 237 while the owner completed all
  520 writes. After cleanup, replay succeeded. BREAK, Q S, playlist
  change and nine background completions passed.
- Two disposable fault builds substituted an absent fork target or
  an invalid adoption request. Both restored the pre-launch maps and
  services and played the next background track. These edits are
  excluded from the build.

### Recheck retained captures

Use the [short schedule](../mame/eou-finish.lua) and
[disk-first schedule](../mame/eou-finish-loaded.lua) with the compact
player observer. Both use the two-entry list with Neon followed by
Star. The loaded trial uses the six-minute dense fixture for Neon.
The observer records PanelAnswer, frame and cursor writes and process
changes. The checker requires the same Shell to launch DIR while the
same worker continues. Inspect the screenshots separately.

```sh
cd build/finish
python3 ../../scripts/check-eou-finish.py life2 load2
python3 ../../scripts/check-eou-navigation.py cycles
python3 ../../scripts/check-eou-refills.py --minutes 12 --budget 22 double22
bash checks.sh
python3 proof.py
```

Captures, media, fault builds and the local lab scripts stay outside Git.

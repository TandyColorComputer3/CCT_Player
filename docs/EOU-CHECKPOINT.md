# Stock EOU research checkpoint · STEADY26

The [reader startup fix](EOU-READER-207.md) remains the default build.
Use [panel](EOU-COMPACT-PLAYER.md) for the interactive player and Browse.
The research branch keeps the earlier player at the repository root.
Build the matched player and sound driver below to reproduce this checkpoint.

## Build from the research checkout

Run from the repository root with Git, LWASM and ToolShed available.
The [builder](../scripts/build-eou-checkpoint.sh) creates a fresh directory
under build and prints its name. It does not mount or edit boot media.

```sh
out=$(sh scripts/build-eou-checkpoint.sh handoff)
echo "$out"
os9 ident "$out/build/cctplay" "$out/build/cctsound"
shasum -a 256 "$out/build/cctplay" "$out/build/cctsound"
```

Read MULTITASKING.md inside that directory, then follow CCT_OPEN_SOUND
in cct_os9.asm to Attach, Install and Finish in cctinstall.inc.
The [base source](../tools/cct-eou-base) preserves the six changed files
from local contribution 2af51fd. Its three unchanged includes come from
the research root. No other checkout or unpublished Git object is needed.

| Output | Bytes | OS-9 CRC | SHA-256 |
| --- | ---: | --- | --- |
| cctplay | 8,876 | 3D988C | `d2864e81b9e78852a03292c322e0a62afce84ca5d5bfa19d45067d6c5ed3ec6b` |
| cctsound | 1,791 | 230D73 driver, DC1855 descriptor | `26c94f3cd44aff13893be43c1df9738aa5735c5fc151e4912d627e3f64054146` |

### Interactive builds

Use `panel` for the [paced driver and steady display](EOU-OPL-SPACING.md).
The earlier builds retain their original binaries.
The [window probe](EOU-TEXT-WINDOW.md) is a standalone test.

| Stage and output | Bytes | OS-9 CRC | SHA-256 |
| --- | ---: | --- | --- |
| panel-v1 cctplay | 11,335 | FCEC7C | `9ed481d871bc87d26348df51abc44812aa909968a11036957c0f10157b0f7fbe` |
| panel-v2 cctplay | 11,377 | 832DBE | `2253a16a34f924129062636e9e61b6ac9acb8fdeca4ae38439dfc5a9b616f747` |
| panel-v1 and panel-v2 cctsound | 1,838 | CC7CF8 driver, DC1855 descriptor | `45575d244da168522337586f531c28fa7892e6ff4fa5314193884318cf7b60f9` |
| panel cctplay | 11,529 | BA7AD3 | `49962830745b05097766082c0f0672930867f69f201a1d098c112ffb79d2d665` |
| panel cctsound | 1,840 | 822724 driver, DC1855 descriptor | `8b9120d4525df6d3b6f3a38a9c378925db81d13d3dc12a99f1df303d3d01f7e0` |

## Reading and rollback order

Pass any stage name to the builder. To compare the previous design,
build launch and use both of its files together. The claim protocol changed.

| Stage | Question and evidence |
| --- | --- |
| base | [Why did DIR fail and the long queue empty?](EOU-QUEUE-REFILLS.md) |
| 207 | [How can the driver return its system mapping?](EOU-ERROR-207.md) |
| 246 | [How can the player refill sooner?](EOU-ERROR-246.md) See also [8 KiB allocation](EOU-8K-ALLOCATION.md). |
| bursts | [How many writes fit in one callback?](EOU-BURST-TIMING.md) |
| gates | [Which notes were compressed?](EOU-NOTE-INTERVALS.md) |
| duration | [How much duration can we restore?](EOU-NOTE-DURATION.md) See [overlapping notes](EOU-NOTE-OVERLAP.md). |
| cap | [Why limit consecutive extended waits?](EOU-CONSECUTIVE-WAITS.md) See [attack delay](EOU-ATTACK-TIMING.md). |
| launch | [Can the disk job start first?](EOU-DISK-FIRST.md) See [Shell+ and error 237](EOU-SHELL-237.md). |
| handoff | [Can the reader keep running during startup?](EOU-READER-207.md) |
| panel-v1 | [Can I browse while a track plays?](EOU-COMPACT-PLAYER.md) |
| panel | [Why restore the OPL delays and update only the clock area?](EOU-OPL-SPACING.md) |
| panel-v2 | [How do we check keys during a long refill?](EOU-NAVIGATION.md) |

## Evidence and limits

The [saved verification report](eou-handoff-checks.txt) covers the
stock EOU MAME captures with GShell, Calculator and Calendar open.
The two expected 237 cases check failure and recovery after uncollected
background jobs. Use Shell+ W after each finished job. It can block
and collects one child. The [launch schedule](../mame/eou-reader-launches.lua)
uses the local observer's on() callback. Links into build/ in the
investigation notes refer to local captures and lab scripts. Full traces,
screenshots, songs, ROMs and disk images remain outside Git.

The reader finished all 3,200 reads in each reproduction. The twelve-minute
dense OPL run completed 141 refills. Long startup under sustained disk
load and a roughly 107 ms peak attack delay remain. Physical CoCoSDC
playback, listening, cancellation and restart under load still need testing.
Earlier physical reports do not qualify this pair. Experimental polling
stays opt-in on the research branch.

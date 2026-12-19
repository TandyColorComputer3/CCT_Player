# Stock EOU research checkpoint · SEEK26

The [reader startup fix](EOU-READER-207.md) remains the default build.
Use [seek](EOU-SEEK.md) for held arrows, Browse paging and CCT progress.
Use [skip](EOU-SKIP.md) for previous and next on the main player.
Use [hold](EOU-HOLD.md) to retain the main display between songs.
Use [edge](EOU-EDGE.md) for folder playback and the final-second bar.
Use [stay](EOU-STAY.md) for persistent Browse, B at the quit prompt and
independent playback. [Finish](EOU-FINISH.md) preserves the FINISH26 pair.
[Panel](EOU-COMPACT-PLAYER.md) preserves the STEADY26 behavior.
The research branch keeps the earlier player at the repository root.
Build the matched player and sound driver below to reproduce this checkpoint.

## Build from the research checkout

Run from the repository root with Git, LWASM and ToolShed available.
The [builder](../scripts/build-eou-checkpoint.sh) creates a fresh directory
under build and prints its name. It does not mount or edit boot media.

```sh
out=$(sh scripts/build-eou-checkpoint.sh seek)
echo "$out"
os9 ident "$out/build/cctplay" "$out/build/cctsound"
shasum -a 256 "$out/build/cctplay" "$out/build/cctsound"
```

Read MULTITASKING.md inside that directory, then follow CCT_OPEN_SOUND
in cct_os9.asm to Attach, Install and Finish in cctinstall.inc.
The [base source](../tools/cct-eou-base) preserves the six changed files
from local contribution 2af51fd. Its three unchanged includes come from
the research root. No other checkout or unpublished Git object is needed.

The example builds SEEK26. The following two reference outputs are for
`handoff` (the default when no stage is given). SEEK26 hashes appear below.

| Output | Bytes | OS-9 CRC | SHA-256 |
| --- | ---: | --- | --- |
| cctplay | 8,876 | 3D988C | `d2864e81b9e78852a03292c322e0a62afce84ca5d5bfa19d45067d6c5ed3ec6b` |
| cctsound | 1,791 | 230D73 driver, DC1855 descriptor | `26c94f3cd44aff13893be43c1df9738aa5735c5fc151e4912d627e3f64054146` |

### Interactive builds

Use `seek` for the latest interactive player. The [paced driver and steady display](EOU-OPL-SPACING.md) first appeared in `panel`.
The earlier builds retain their original binaries.
The [window probe](EOU-TEXT-WINDOW.md) is a standalone test.

| Stage and output | Bytes | OS-9 CRC | SHA-256 |
| --- | ---: | --- | --- |
| panel-v1 cctplay | 11,335 | FCEC7C | `9ed481d871bc87d26348df51abc44812aa909968a11036957c0f10157b0f7fbe` |
| panel-v2 cctplay | 11,377 | 832DBE | `2253a16a34f924129062636e9e61b6ac9acb8fdeca4ae38439dfc5a9b616f747` |
| panel-v1 and panel-v2 cctsound | 1,838 | CC7CF8 driver, DC1855 descriptor | `45575d244da168522337586f531c28fa7892e6ff4fa5314193884318cf7b60f9` |
| panel cctplay | 11,529 | BA7AD3 | `49962830745b05097766082c0f0672930867f69f201a1d098c112ffb79d2d665` |
| panel cctsound | 1,840 | 822724 driver, DC1855 descriptor | `8b9120d4525df6d3b6f3a38a9c378925db81d13d3dc12a99f1df303d3d01f7e0` |
| finish cctplay | 11,739 | F59A49 | `70f29905dfdebd2b07ab0b91b5951d16b7c0145b1c3b39cab125d9e9b920e64a` |
| finish cctsound | 1,843 | FDC471 driver, DC1855 descriptor | `9e1773b14acc0942c92c0c1e70050dd2cc5a8307cae683f7e17a2abbe9cce742` |
| stay cctplay | 12,128 | CABA8E | `851a895766d37f953f824ac9698461cd93660d1dad037475982050791378ec34` |
| stay cctsound | 1,843 | FDC471 driver, DC1855 descriptor | Same as finish |
| edge cctplay | 12,208 | 81A33A | `44ff80d5eb4caedff0ca1d98a40e69fe9a5ac6c8438f3f52db19c79bde1a476c` |
| edge cctsound | 1,843 | FDC471 driver, DC1855 descriptor | Same as finish |
| hold cctplay | 12,253 | A535DF | `6400110e06d6ce7cb258a5ce56614aca1a7aef38baef460d6a6450f7d2135f60` |
| hold cctsound | 1,843 | FDC471 driver, DC1855 descriptor | Same as finish |
| skip cctplay | 12,506 | 34A02C | `03078ce8794bc6358bdb21bf31ad019ff1b9a4746b07c9e41112992a2a0d243e` |
| skip cctsound | 1,843 | FDC471 driver, DC1855 descriptor | Same as finish |
| seek cctplay | 13,224 | A963AE | `a010054c30a17a06f992cfcfa37f8642409d55281f3b4e6d9ede6ad130cfa51f` |
| seek cctsound | 1,843 | 80E425 driver, DC1855 descriptor | `1238f2e98285527345d9c24073cbdd54ffb4389bd5f9f2c2c4afa90ed80b2295` |

## Reading and rollback order

Pass any stage name to the builder. For the preceding player, build `skip`.
Always use the player and companion from the same stage. The claim
protocol changed at `handoff` and again at `finish`.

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
| finish | [How can Shell return while the track finishes?](EOU-FINISH.md) |
| stay | [How does Browse survive a song change or the last note?](EOU-STAY.md) |
| edge | [How do folder order and the final second work?](EOU-EDGE.md) |
| hold | [How does the main player stay visible during loading?](EOU-HOLD.md) |
| skip | [How do the arrows change tracks without disturbing Browse?](EOU-SKIP.md) |
| seek | [How do held keys and CCT progress work?](EOU-SEEK.md) |

## SEEK26 evidence and limits

The [SEEK26 report](eou-seek-checks.txt) covers register comparisons,
progress frames, disk load and cartridge readback. Use a matched pair.
The status call now returns a clock sample in A. Physical checks remain open.

## SKIP26 evidence and limits

The [SKIP26 report](eou-skip-checks.txt) covers main player arrows,
playlist and folder boundaries, retained frames, cleanup and replay.
The original 15-key Browse schedule passed with a 2.517 second peak
under disk load. The new main player arrows were tested separately
without that load. Physical CoCo verification is still pending.

## HOLD26 evidence and limits

The [HOLD26 report](eou-hold-checks.txt) covers the interactive player.
MAME recorded one replacement frame after the next song started in
each of five transitions. The 12-minute dense test matched 263,720
register writes. Heavy disk activity still delayed startup and the
longest of 15 navigation updates took 1.981 seconds. Physical CoCoSDC
display, audio and restart checks remain open. No boot changes are needed.

## Default handoff evidence and limits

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

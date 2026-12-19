# Browse during long queue refills

Run from the research root with LWASM, Git and ToolShed. The default
remains handoff. Use panel-v1 for the earlier display and panel-v2 for
the faster one measured here. See [current panel](EOU-OPL-SPACING.md). The [controls](EOU-COMPACT-PLAYER.md) are unchanged.

```sh
out=$(sh scripts/build-eou-checkpoint.sh panel-v2)
echo "$out"
os9 ident "$out/build/cctplay" "$out/build/cctsound"
```

Open cct_os9.asm in the printed directory. Follow CCT_MAP_QUEUE,
CCT_PUT and CCT_MID_BLOCK in the [assembly change](../tools/cct-eou-navigation.patch).
A 1,600-record block can take seconds to fill while diskstress runs.
Previously, keys waited until publication or a queue sleep.

The player now checks after at least 240 records, up to six extra
times per block. OPL groups can cross the threshold. The next normal
write checks the byte offset, leaving the fast copy loop intact.
The producer keeps the unfinished block private. A closed browser
and no key ready cost one SS.Ready call at a checkpoint. An open
directory can advance one record. Both paths still defer panel work
below 12 ready blocks. Background playback and initial fill skip
the extra OS calls. Quit and track changes reuse normal cleanup.

## MAME comparison

Patched Mega Mini MAME 0.289, HD6309, 2 MiB, stock EOU, GShell,
Calculator and Calendar. The same 3,200-read job started before the
six-minute OPL3 song on both boots. The [schedule](../mame/eou-navigation.lua)
repeats B, Down, Right, Left, B three times. Each key was scheduled
during disk activity. Input measures scheduled time to the player's
key handler. Frame measures scheduled time to the first successful
display write return after that key. Neither measures physical display
latency or time to list every entry.

| Measurement | panel-v1 | panel-v2 |
| --- | ---: | ---: |
| First five keys, slowest input | 4.209 s | 0.988 s |
| First five keys, slowest frame | 4.268 s | 1.840 s |
| All 15 keys, median input | 2.277 s | 0.521 s |
| All 15 keys, slowest input | 5.772 s | 1.068 s |
| All 15 keys, slowest frame | 5.938 s | 1.873 s |
| Minimum blocks ready at refill publication | 21 | 17 |
| Peak late OPL write on this fixture | 51.352 ms | 51.307 ms |
| Initial attachment attempts | 2 | 5 |

Both completed all 131,860 writes in order with the same 22-write
callback budget, restored the observed maps and services, and replayed.
The additional checks used some queue reserve. The initial 207 retries
preceded any mid-block checks. There was no user-visible failure.
Do not infer an improvement in audio timing from the small difference
in peak lateness. The dense fixture does not exercise melodic gates.

Early short trials with full panel updates every 80 or 160 records
left 17 ready at the lowest refill by 330 s. Skipping idle redraws
and spacing checks by 240 records left 22 by that point. The first
five input delays peaked at 1.381, 2.125 and 0.988 s for the lighter
120-, 180- and 240-record trials. These schedule-dependent results
support a simple interval, not a guaranteed latency bound.

[Saved results](eou-navigation-checks.txt) include the 12-minute
background run, 141 refills, 263,720 ordered writes, nine Shell+
completions with W, narrow windows, rejection, stop, finish and
restart. The separate [Enter test](../build/nav240/cut/run.log)
stopped the dense song during a refill and completed the selected
short song. The observer checked disposable boot disks, startup,
OS9Boot and binary readbacks. The driver bundle is byte-identical
to panel-v1. The player grew by 42 code bytes and two data bytes.

Recheck retained local captures from the repository root. The observer
logs input at CONVERT_UPPERCASE and paint at DrawExit using the LWASM
listing. Review the screens separately. The [child](../build/nav240/cycles/child2.png),
[parent](../build/nav240/cycles/parent2.png) and [return](../build/nav240/cycles/back2.png)
show the third trip.

```sh
python3 scripts/check-eou-navigation.py build/nav0/cycles build/nav240/cycles
python3 scripts/check-eou-refills.py --minutes 12 --budget 22 build/nav240/double22
python3 scripts/check-eou-shell.py waited build/nav240/collect
```

**NOT RUN on a physical CoCo.** On CoCoSDC check cursor response,
folder contents, dense-note spacing and any missed beats while another
job reads from disk. Repeat stop and restart during a refill. This
MAME comparison used register traces without listening. Larger
directories, slower hardware and other disk controllers remain open.

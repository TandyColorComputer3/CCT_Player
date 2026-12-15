#!/usr/bin/env bash
# Use unmounted, private writable media. The input DSK must contain the
# matching /rollpkg and /rolltest modules built by build-phase7.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE7_LAB:?private lab directory with boot.dsk, eou.vhd, tracks.vhd}"
: "${PHASE7_DISK:?private test DSK with rollpkg and rolltest}"
: "${PHASE7_OUTPUT:?new absolute output directory}"
: "${PHASE7_MAME:?cycle-counter diagnostic MAME binary}"
: "${PHASE7_ROMPATH:?MAME ROM path}"
[[ $PHASE7_OUTPUT = /* && ! -e $PHASE7_OUTPUT ]]
mkdir -p "$PHASE7_OUTPUT"/{cfg,nvram}
cp "$PHASE7_DISK" "$PHASE7_OUTPUT/test.dsk"
env SDL_VIDEODRIVER=dummy PHASE7_QUEUE_DIR="$PHASE7_OUTPUT" \
 "$PHASE7_MAME" coco3h -ramsize "${PHASE7_RAMSIZE:-2M}" \
 -ext megamini -ext:megamini:slot4 fdc -flop1 "$PHASE7_LAB/boot.dsk" \
 -flop2 "$PHASE7_OUTPUT/test.dsk" -hard1 "$PHASE7_LAB/eou.vhd" \
 -hard2 "$PHASE7_LAB/tracks.vhd" -rompath "$PHASE7_ROMPATH" \
 -cfg_directory "$PHASE7_OUTPUT/cfg" -nvram_directory "$PHASE7_OUTPUT/nvram" \
 -video none -sound none -skip_gameinfo -nothrottle \
 -autoboot_script "$PWD/mame/phase7-queue-capture.lua" -autoboot_delay 0 \
 -seconds_to_run 150 > "$PHASE7_OUTPUT/run.log" 2>&1
rg -q '^PROBE passed$' "$PHASE7_OUTPUT/run.log" || { echo 'Queue probe did not pass' >&2; exit 1; }
rg -q '^KERNEL f000 crc=9d89be matched$' "$PHASE7_OUTPUT/run.log" || { echo 'Kernel mismatch' >&2; exit 1; }
python3 scripts/analyze-phase7-queue.py "$PHASE7_OUTPUT/events.csv"

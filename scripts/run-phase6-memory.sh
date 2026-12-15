#!/usr/bin/env bash
# Sample private EOU allocator maps before/after launching GShell.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE6_LAB:?private unmounted boot.dsk, eou.vhd, tracks.vhd directory}"
: "${PHASE6_OUTPUT:?new absolute output directory}"
: "${PHASE6_MAME:?MAME binary}"
: "${PHASE6_ROMPATH:?MAME rompath}"
[[ $PHASE6_OUTPUT = /* && ! -e $PHASE6_OUTPUT ]]
mkdir -p "$PHASE6_OUTPUT"
env SDL_VIDEODRIVER=dummy PHASE6_MEMORY_DIR="$PHASE6_OUTPUT" \
 "$PHASE6_MAME" coco3h -ramsize "${PHASE6_RAMSIZE:-2M}" \
 -ext megamini -ext:megamini:slot4 fdc -flop1 "$PHASE6_LAB/boot.dsk" \
 -hard1 "$PHASE6_LAB/eou.vhd" -hard2 "$PHASE6_LAB/tracks.vhd" \
 -rompath "$PHASE6_ROMPATH" -cfg_directory "$PHASE6_OUTPUT/cfg" \
 -nvram_directory "$PHASE6_OUTPUT/nvram" -video none -sound none \
 -skip_gameinfo -nothrottle -autoboot_script "$PWD/mame/phase6-memory-snapshot.lua" \
 -autoboot_delay 0 -seconds_to_run 120 > "$PHASE6_OUTPUT/run.log" 2>&1

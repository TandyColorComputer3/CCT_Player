#!/usr/bin/env bash
# Transport-only probe. Input media must be private, writable and unmounted.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE6_LAB:?directory with private boot.dsk, eou.vhd, tracks.vhd}"
: "${PHASE6_DISK:?private DSK with matching bcpkg and blockprobe}"
: "${PHASE6_OUTPUT:?new absolute output directory}"
: "${PHASE6_MAME:?Phase 4 cycle-counter MAME binary}"
: "${PHASE6_ROMPATH:?MAME rompath}"
[[ $PHASE6_OUTPUT = /* && ! -e $PHASE6_OUTPUT ]]
mkdir -p "$PHASE6_OUTPUT"
cp "$PHASE6_DISK" "$PHASE6_OUTPUT/test.dsk"
env SDL_VIDEODRIVER=dummy PHASE6_BLOCK_DIR="$PHASE6_OUTPUT" \
 PHASE6_DRIVER_SIZE=300 PHASE6_DRIVER_CRC=4f2bb6 PHASE6_PROBE_SIZE=201 \
 PHASE6_PROBE_CRC=6c5a6e PHASE6_SET_OFFSET=110 PHASE6_MOVE_CALL=243 \
 PHASE6_MOVE_RETURN=246 PHASE6_PASS_OFFSET=165 PHASE6_FAIL_OFFSET=193 \
 "$PHASE6_MAME" coco3h -ramsize "${PHASE6_RAMSIZE:-2M}" \
 -ext megamini -ext:megamini:slot4 fdc -flop1 "$PHASE6_LAB/boot.dsk" \
 -flop2 "$PHASE6_OUTPUT/test.dsk" -hard1 "$PHASE6_LAB/eou.vhd" \
 -hard2 "$PHASE6_LAB/tracks.vhd" -rompath "$PHASE6_ROMPATH" \
 -cfg_directory "$PHASE6_OUTPUT/cfg" -nvram_directory "$PHASE6_OUTPUT/nvram" \
 -video none -sound none -skip_gameinfo -nothrottle \
 -autoboot_script "$PWD/mame/phase6-block-capture.lua" -autoboot_delay 0 \
 -seconds_to_run 150 > "$PHASE6_OUTPUT/run.log" 2>&1
if ! rg -q '^PROBE passed$' "$PHASE6_OUTPUT/run.log"; then
  echo 'Transport probe did not reach its passing marker' >&2
  exit 1
fi

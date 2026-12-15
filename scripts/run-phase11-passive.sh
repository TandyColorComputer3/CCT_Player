#!/usr/bin/env bash
# Passive MAME taps only. Every provided image must be private and unmounted.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE11_LAB:?private lab with boot.dsk eou.vhd tracks.vhd}"
: "${PHASE11_DISK:?private readable RBF disk}"
: "${PHASE11_OUTPUT:?new absolute output directory}"
: "${PHASE11_MAME:?read-only cycle-counter diagnostic MAME}"
: "${PHASE11_ROMPATH:?local ROM path}"
[[ $PHASE11_OUTPUT = /* && ! -e $PHASE11_OUTPUT ]]
mkdir -p "$PHASE11_OUTPUT"/{cfg,nvram}
cp "$PHASE11_DISK" "$PHASE11_OUTPUT/test.dsk"
env SDL_VIDEODRIVER=dummy PHASE11_DIR="$PHASE11_OUTPUT" PHASE11_BOOT_DIR="$PHASE11_OUTPUT" "$PHASE11_MAME" coco3h \
 -ramsize "${PHASE11_RAMSIZE:-2M}" -ext megamini -ext:megamini:slot4 fdc \
 -flop1 "$PHASE11_LAB/boot.dsk" -flop2 "$PHASE11_OUTPUT/test.dsk" \
 -hard1 "$PHASE11_LAB/eou.vhd" -hard2 "$PHASE11_LAB/tracks.vhd" \
 -rompath "$PHASE11_ROMPATH" -cfg_directory "$PHASE11_OUTPUT/cfg" \
 -nvram_directory "$PHASE11_OUTPUT/nvram" -video none -sound none \
 -skip_gameinfo -nothrottle -autoboot_script "$PWD/${PHASE11_SCRIPT:-mame/phase11-passive-timer.lua}" \
 -autoboot_delay 0 -seconds_to_run 130 > "$PHASE11_OUTPUT/run.log" 2>&1
rg -q '^PASSIVE CAPTURE COMPLETE$' "$PHASE11_OUTPUT/run.log" || { echo 'Passive capture incomplete' >&2; exit 1; }

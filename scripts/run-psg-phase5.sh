#!/usr/bin/env bash
# Isolated CoCoPSG/GShell regression. All supplied media must be private.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PSG_PHASE5_LAB:?directory with private boot.dsk, eou.vhd, tracks.vhd}"
: "${PSG_PHASE5_DISK:?private DSK with cctirq, psgpkg, psg30.vgm and silentprog}"
: "${PSG_PHASE5_OUTPUT:?new absolute output directory}"
: "${PSG_PHASE5_MAME:?Phase 4 cycle-counter MAME binary}"
: "${PSG_PHASE5_ROMPATH:?MAME rompath}"
[[ $PSG_PHASE5_OUTPUT = /* && ! -e $PSG_PHASE5_OUTPUT ]]
mkdir -p "$PSG_PHASE5_OUTPUT"
cp "$PSG_PHASE5_DISK" "$PSG_PHASE5_OUTPUT/test.dsk"
env SDL_VIDEODRIVER=dummy OPL_CAPTURE_DIR="$PSG_PHASE5_OUTPUT" \
  OPL_CAPTURE_COMMAND='/d1/cctirq -l 0 /d1/psg30.vgm &' \
  OPL_CAPTURE_PRELOAD='load /d1/psgpkg' OPL_CAPTURE_BACKGROUND='/d1/silentprog &' \
  OPL_CAPTURE_SILENT_PROGRESS=1 OPL_CAPTURE_PLAY_AT=85 OPL_CAPTURE_GSHELL_AFTER=2 \
  OPL_CAPTURE_SECONDS=36 OPL_CAPTURE_DRIVER_CRC=d54642 OPL_CAPTURE_DRIVER_SIZE=1089 \
  OPL_CAPTURE_IRQ_OFFSET=516 OPL_CAPTURE_APPEND_OFFSET=361 OPL_CAPTURE_OK_OFFSET=277 \
  OPL_CAPTURE_CAPACITY=256 OPL_CAPTURE_PORT_LO=65374 OPL_CAPTURE_PORT_HI=65375 \
  OPL_CAPTURE_EXTRA='190:setstat,365:lock-entry,451:lock-exit,544:next,594:consume,1051:write-psg' \
  OPL_CAPTURE_USER_CRC=5c3541 OPL_CAPTURE_USER_SIZE=6973 \
  OPL_CAPTURE_USER='5048:producer-set-call,5051:producer-set-return,5078:producer-get-call,5081:producer-get-return,5093:producer-sleep-call,5096:producer-sleep-return,5010:producer-yield-call,5013:producer-yield-return,4106:producer-coarse-sleep-call,4109:producer-coarse-sleep-return,5199:producer-drain-sleep-call,5202:producer-drain-sleep-return' \
  "$PSG_PHASE5_MAME" coco3h -ramsize "${PSG_PHASE5_RAMSIZE:-2M}" -ext multi -ext:multi:slot4 fdc \
  -ext:multi:slot2 ccpsg -flop1 "$PSG_PHASE5_LAB/boot.dsk" \
  -flop2 "$PSG_PHASE5_OUTPUT/test.dsk" -hard1 "$PSG_PHASE5_LAB/eou.vhd" \
  -hard2 "$PSG_PHASE5_LAB/tracks.vhd" -rompath "$PSG_PHASE5_ROMPATH" \
  -cfg_directory "$PSG_PHASE5_OUTPUT/cfg" -nvram_directory "$PSG_PHASE5_OUTPUT/nvram" \
  -video none -sound none -skip_gameinfo -nothrottle \
  -autoboot_script "$PWD/mame/opl-sleep-capture.lua" -autoboot_delay 0 \
  -seconds_to_run 180 > "$PSG_PHASE5_OUTPUT/run.log" 2>&1
python3 scripts/analyze-opl-cycles.py "$PSG_PHASE5_OUTPUT" > "$PSG_PHASE5_OUTPUT/summary.json"

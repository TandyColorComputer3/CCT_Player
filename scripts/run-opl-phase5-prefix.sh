#!/usr/bin/env bash
# Paired vs scalar predecoded experiments; NOT a full streamed-player test.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${OPL_PHASE5_LAB:?directory containing private boot.dsk, eou.vhd, tracks.vhd}"
: "${OPL_PHASE5_DISK:?private DSK containing matching oplpre, predecode.dat and oplpkg}"
: "${OPL_PHASE5_OUTPUT:?new absolute output directory}"
: "${OPL_PHASE5_MAME:?Phase 4 cycle-counter MAME binary}"
: "${OPL_PHASE5_ROMPATH:?MAME rompath}"
case "${1:-}" in
 C) crc=3c8187; size=1428; irq=710; app=497; ok=311; next=738; consume=808; write=1248
    usercrc=eb3e8c; usersize=440
    user='224:user-call,227:user-return,311:producer-sleep-call,314:producer-sleep-return,352:producer-yield-call,355:producer-yield-return,401:producer-drain-sleep-call,404:producer-drain-sleep-return';;
 D) crc=268350; size=1538; irq=820; app=509; ok=323; next=848; consume=918; write=1358
    usercrc=b7b959; usersize=527
    user='236:user-pair-call,239:user-pair-return,311:user-call,314:user-return,398:producer-sleep-call,401:producer-sleep-return,439:producer-yield-call,442:producer-yield-return,488:producer-drain-sleep-call,491:producer-drain-sleep-return';;
 *) echo 'Usage: bash scripts/run-opl-phase5-prefix.sh C|D' >&2; exit 2;;
esac
[[ $OPL_PHASE5_OUTPUT = /* && ! -e $OPL_PHASE5_OUTPUT ]]
mkdir -p "$OPL_PHASE5_OUTPUT"
cp "$OPL_PHASE5_DISK" "$OPL_PHASE5_OUTPUT/test.dsk"
env SDL_VIDEODRIVER=dummy OPL_CAPTURE_DIR="$OPL_PHASE5_OUTPUT" \
  OPL_CAPTURE_COMMAND='/d1/oplpre &' OPL_CAPTURE_PRELOAD='load /d1/oplpkg' \
  OPL_CAPTURE_GSHELL_AFTER=2 OPL_CAPTURE_SECONDS=12 \
  OPL_CAPTURE_DRIVER_CRC="$crc" OPL_CAPTURE_DRIVER_SIZE="$size" \
  OPL_CAPTURE_IRQ_OFFSET="$irq" OPL_CAPTURE_APPEND_OFFSET="$app" OPL_CAPTURE_OK_OFFSET="$ok" \
  OPL_CAPTURE_EXTRA="190:setstat,$next:next,$consume:consume,$write:write-opl" \
  OPL_CAPTURE_USER_CRC="$usercrc" OPL_CAPTURE_USER_SIZE="$usersize" OPL_CAPTURE_USER="$user" \
  "$OPL_PHASE5_MAME" coco3h -ramsize 2M -ext megamini -ext:megamini:slot4 fdc \
  -flop1 "$OPL_PHASE5_LAB/boot.dsk" -flop2 "$OPL_PHASE5_OUTPUT/test.dsk" \
  -hard1 "$OPL_PHASE5_LAB/eou.vhd" -hard2 "$OPL_PHASE5_LAB/tracks.vhd" \
  -rompath "$OPL_PHASE5_ROMPATH" -cfg_directory "$OPL_PHASE5_OUTPUT/cfg" \
  -nvram_directory "$OPL_PHASE5_OUTPUT/nvram" -video none -sound none \
  -skip_gameinfo -nothrottle -autoboot_script "$PWD/mame/opl-sleep-capture.lua" \
  -autoboot_delay 0 -seconds_to_run 110 > "$OPL_PHASE5_OUTPUT/run.log" 2>&1
python3 scripts/analyze-opl-cycles.py "$OPL_PHASE5_OUTPUT" > "$OPL_PHASE5_OUTPUT/summary.json"
python3 scripts/analyze-opl-sleep.py "$OPL_PHASE5_OUTPUT" > "$OPL_PHASE5_OUTPUT/sleep-summary.json"

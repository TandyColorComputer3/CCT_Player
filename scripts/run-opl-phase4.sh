#!/usr/bin/env bash
# Read-only host tracing; input media must be private copies and unmounted.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${OPL_PHASE4_LAB:?absolute directory with private boot.dsk, eou.vhd, tracks.vhd}"
: "${OPL_PHASE4_DISK:?private test disk containing the selected player and oplpkg}"
: "${OPL_PHASE4_OUTPUT:?new absolute output directory}"
: "${OPL_PHASE4_MAME:?separate cycle-counter MAME binary}"
: "${OPL_PHASE4_ROMPATH:?MAME rompath}"
case "${1:-}" in
  stream|recheck)
    command='/d1/cctopl -l 0 /h1/vgm/doom/11_I_Saw.vgm &'
    crc=7d546f; size=1402; irq=684; app=497; ok=311
    extra='190:setstat,501:lock-entry,619:lock-exit,712:next,782:consume,1222:write-opl'
    user='4811:producer-set-call,4814:producer-set-return,4841:producer-get-call,4844:producer-get-return'
    if [[ $1 == stream ]]; then
      usercrc=864fdd; usersize=6747
      user+=',4856:producer-sleep-call,4859:producer-sleep-return'
    else
      usercrc=1bf90b; usersize=6753
      user+=',4862:producer-sleep-call,4865:producer-sleep-return,4748:producer-yield-call,4751:producer-yield-return'
    fi;;
  scalar)
    command='/d1/oplpre &'; crc=7d546f; size=1402; irq=684; app=497; ok=311
    extra='190:setstat,501:lock-entry,619:lock-exit,712:next,782:consume,1222:write-opl'
    usercrc=8181b3; usersize=400
    user='224:user-call,227:user-return,187:user-next,281:user-accepted';;
  pair)
    command='/d1/oplpre &'; crc=999156; size=1512; irq=794; app=509; ok=323
    extra='190:setstat,611:lock-entry,729:lock-exit,571:pair-partial,590:pair-rejected,822:next,892:consume,1332:write-opl'
    usercrc=5462f0; usersize=485
    user='236:user-pair-call,239:user-pair-return,309:user-call,312:user-return,187:user-next,366:user-accepted';;
  *) echo 'Usage: bash scripts/run-opl-phase4.sh stream|recheck|scalar|pair' >&2; exit 2;;
esac
[[ $OPL_PHASE4_OUTPUT = /* && ! -e $OPL_PHASE4_OUTPUT ]]
mkdir -p "$OPL_PHASE4_OUTPUT"
cp "$OPL_PHASE4_DISK" "$OPL_PHASE4_OUTPUT/test.dsk"
env SDL_VIDEODRIVER=dummy OPL_CAPTURE_DIR="$OPL_PHASE4_OUTPUT" \
  OPL_CAPTURE_COMMAND="$command" OPL_CAPTURE_PRELOAD='load /d1/oplpkg' \
  OPL_CAPTURE_GSHELL_AFTER=2 OPL_CAPTURE_SECONDS=9 \
  OPL_CAPTURE_DRIVER_CRC="$crc" OPL_CAPTURE_DRIVER_SIZE="$size" \
  OPL_CAPTURE_IRQ_OFFSET="$irq" OPL_CAPTURE_APPEND_OFFSET="$app" \
  OPL_CAPTURE_OK_OFFSET="$ok" OPL_CAPTURE_EXTRA="$extra" \
  OPL_CAPTURE_USER_CRC="$usercrc" OPL_CAPTURE_USER_SIZE="$usersize" \
  OPL_CAPTURE_USER="$user" "$OPL_PHASE4_MAME" coco3h -ramsize 2M \
  -ext megamini -ext:megamini:slot4 fdc \
  -flop1 "$OPL_PHASE4_LAB/boot.dsk" -flop2 "$OPL_PHASE4_OUTPUT/test.dsk" \
  -hard1 "$OPL_PHASE4_LAB/eou.vhd" -hard2 "$OPL_PHASE4_LAB/tracks.vhd" \
  -rompath "$OPL_PHASE4_ROMPATH" -cfg_directory "$OPL_PHASE4_OUTPUT/cfg" \
  -nvram_directory "$OPL_PHASE4_OUTPUT/nvram" -video none -sound none \
  -skip_gameinfo -nothrottle -autoboot_script "$PWD/mame/opl-cycle-capture.lua" \
  -autoboot_delay 0 -seconds_to_run 110 > "$OPL_PHASE4_OUTPUT/run.log" 2>&1
python3 scripts/analyze-opl-cycles.py "$OPL_PHASE4_OUTPUT" > "$OPL_PHASE4_OUTPUT/summary.json"

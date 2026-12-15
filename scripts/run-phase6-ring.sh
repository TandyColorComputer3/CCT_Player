#!/usr/bin/env bash
# 1,024-entry scalar-ring comparison, justified by local event-density data.
# Isolated experimental driver only; not the Phase 6 block architecture.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE6_LAB:?directory of private unmounted boot.dsk, eou.vhd, tracks.vhd}"
: "${PHASE6_DISK:?private DSK with baseline cctopl, 1024-entry oplpkg, silentprog}"
: "${PHASE6_OUTPUT:?new absolute output directory}"
: "${PHASE6_MAME:?Phase 4 cycle-counter MAME binary}"
: "${PHASE6_ROMPATH:?MAME rompath}"
[[ $PHASE6_OUTPUT = /* && ! -e $PHASE6_OUTPUT ]]
mkdir -p "$PHASE6_OUTPUT"
cp "$PHASE6_DISK" "$PHASE6_OUTPUT/test.dsk"
env SDL_VIDEODRIVER=dummy OPL_CAPTURE_DIR="$PHASE6_OUTPUT" \
 OPL_CAPTURE_COMMAND='/d1/cctopl -l 0 /h1/vgm/doom/11_I_Saw.vgm &' \
 OPL_CAPTURE_PRELOAD='load /d1/oplpkg' OPL_CAPTURE_BACKGROUND='/d1/silentprog &' \
 OPL_CAPTURE_SILENT_PROGRESS=1 OPL_CAPTURE_PLAY_AT=85 OPL_CAPTURE_GSHELL_AFTER=2 \
 OPL_CAPTURE_SECONDS=170 OPL_CAPTURE_DRIVER_CRC=b29527 OPL_CAPTURE_DRIVER_SIZE=1397 \
 OPL_CAPTURE_IRQ_OFFSET=683 OPL_CAPTURE_APPEND_OFFSET=500 OPL_CAPTURE_OK_OFFSET=311 \
 OPL_CAPTURE_STATE_OFFSET=44 OPL_CAPTURE_COUNT_OFFSET=38 OPL_CAPTURE_TICK_OFFSET=36 \
 OPL_CAPTURE_BUDGET_OFFSET=47 OPL_CAPTURE_UNDER_OFFSET=49 OPL_CAPTURE_LAST_OFFSET=45 \
 OPL_CAPTURE_CAPACITY=1024 \
 OPL_CAPTURE_EXTRA='190:setstat,504:lock-entry,618:lock-exit,711:next,779:consume,1217:write-opl' \
 OPL_CAPTURE_USER_CRC=864fdd OPL_CAPTURE_USER_SIZE=6747 \
 OPL_CAPTURE_USER='4811:producer-set-call,4814:producer-set-return,4841:producer-get-call,4844:producer-get-return,4856:producer-sleep-call,4859:producer-sleep-return,4748:producer-yield-call,4751:producer-yield-return' \
 "$PHASE6_MAME" coco3h -ramsize "${PHASE6_RAMSIZE:-2M}" \
 -ext megamini -ext:megamini:slot4 fdc -flop1 "$PHASE6_LAB/boot.dsk" \
 -flop2 "$PHASE6_OUTPUT/test.dsk" -hard1 "$PHASE6_LAB/eou.vhd" \
 -hard2 "$PHASE6_LAB/tracks.vhd" -rompath "$PHASE6_ROMPATH" \
 -cfg_directory "$PHASE6_OUTPUT/cfg" -nvram_directory "$PHASE6_OUTPUT/nvram" \
 -video none -sound none -skip_gameinfo -nothrottle \
 -autoboot_script "${PHASE6_OBSERVER:-$PWD/mame/phase6-alloc-capture.lua}" \
 -autoboot_delay 0 -seconds_to_run 320 > "$PHASE6_OUTPUT/run.log" 2>&1
echo 'Capture complete; inspect run.log and event/state traces before assigning a result.'

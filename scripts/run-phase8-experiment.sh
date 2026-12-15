#!/usr/bin/env bash
# Isolated EOU lab images must be private, writable and unmounted.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE8_LAB:?private boot/VHD directory}"
: "${PHASE8_DISK:?private staged DSK}"
: "${PHASE8_OUTPUT:?new absolute output directory}"
: "${PHASE8_MAME:?cycle-counter MAME}"
: "${PHASE8_ROMPATH:?MAME ROM path}"
case "${1:-}" in
 consumer) var=PHASE8_BENCH_DIR; observer=mame/phase8-consumer-capture.lua;;
 irq) var=PHASE9_IRQ_DIR; observer=mame/phase9-irq-capture.lua;;
 guard) var=PHASE9_GUARD_DIR; observer=mame/phase9-guard-capture.lua;;
 burst) var=PHASE9_BURST_DIR; observer=mame/phase9-burst-capture.lua;;
 window) var=PHASE9_WINDOW_DIR; observer=mame/phase9-window-capture.lua;;
 workload) var=PHASE9_WORKLOAD_DIR; observer=mame/phase9-workload-capture.lua;;
 adaptive) var=PHASE10_ADAPTIVE_DIR; observer=mame/phase10-adaptive-capture.lua;;
 gui) var=PHASE10_GUI_DIR; observer=mame/phase10-gshell-capture.lua;;
 load) var=PHASE8_LOAD_DIR; observer=mame/phase8-load-capture.lua;;
 delay) var=PHASE8_DELAY_DIR; observer=mame/phase8-delay-capture.lua;;
 ownership) var=PHASE8_OWN_DIR; observer=mame/phase8-ownership-capture.lua;;
 exit) var=PHASE8_EXIT_DIR; observer=mame/phase8-exit-capture.lua;;
 *) echo 'Usage: bash scripts/run-phase8-experiment.sh consumer|load|irq|guard|burst|window|workload|adaptive|gui|delay|ownership|exit' >&2; exit 2;;
esac
[[ $PHASE8_OUTPUT = /* && ! -e $PHASE8_OUTPUT ]]
mkdir -p "$PHASE8_OUTPUT"/{cfg,nvram}
cp "$PHASE8_DISK" "$PHASE8_OUTPUT/test.dsk"
env SDL_VIDEODRIVER=dummy "$var=$PHASE8_OUTPUT" "$PHASE8_MAME" coco3h \
 -ramsize "${PHASE8_RAMSIZE:-2M}" -ext megamini -ext:megamini:slot4 fdc \
 -flop1 "$PHASE8_LAB/boot.dsk" -flop2 "$PHASE8_OUTPUT/test.dsk" \
 -hard1 "$PHASE8_LAB/eou.vhd" -hard2 "$PHASE8_LAB/tracks.vhd" \
 -rompath "$PHASE8_ROMPATH" -cfg_directory "$PHASE8_OUTPUT/cfg" \
 -nvram_directory "$PHASE8_OUTPUT/nvram" -video none -sound none \
 -skip_gameinfo -nothrottle -autoboot_script "$PWD/$observer" \
 -autoboot_delay 0 -seconds_to_run 150 > "$PHASE8_OUTPUT/run.log" 2>&1
rg -q '^PROBE passed$' "$PHASE8_OUTPUT/run.log" || { echo 'Guest did not pass' >&2; exit 1; }
if [[ $1 == consumer || $1 == load || $1 == irq ]]; then python3 scripts/analyze-phase8-consumer.py "$PHASE8_OUTPUT/events.csv"; fi
if [[ $1 == delay ]]; then python3 scripts/analyze-phase7-queue.py "$PHASE8_OUTPUT/events.csv"; fi

#!/usr/bin/env bash
# Host-only observer; all supplied boot/VHD/DSK media must be private copies.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${OPL_PHASE5_LAB:?absolute directory with private boot.dsk, eou.vhd, tracks.vhd}"
: "${OPL_PHASE5_DISK:?private DSK with selected cctopl, oplpkg and silentprog}"
: "${OPL_PHASE5_OUTPUT:?new absolute output directory}"
: "${OPL_PHASE5_MAME:?separate Phase 4 cycle-counter MAME binary}"
: "${OPL_PHASE5_ROMPATH:?MAME rompath}"
case "${1:-}" in
  A) drivercrc=7d546f; driversize=1402; irq=684; next=712; consume=782; write=1222
     usercrc=864fdd; usersize=6747; sleep=4856; drain=4967;;
  B) drivercrc=7d546f; driversize=1402; irq=684; next=712; consume=782; write=1222
     usercrc=1bf90b; usersize=6753; sleep=4862; drain=4973;;
  C) drivercrc=3c8187; driversize=1428; irq=710; next=738; consume=808; write=1248
     usercrc=6bc040; usersize=6786; sleep=4894; drain=5006;;
  *) echo 'Usage: bash scripts/run-opl-phase5.sh A|B|C' >&2; exit 2;;
esac
[[ $OPL_PHASE5_OUTPUT = /* && ! -e $OPL_PHASE5_OUTPUT ]]
mkdir -p "$OPL_PHASE5_OUTPUT"
cp "$OPL_PHASE5_DISK" "$OPL_PHASE5_OUTPUT/test.dsk"
extra="190:setstat,501:lock-entry,619:lock-exit,$next:next,$consume:consume,$write:write-opl"
user="4811:producer-set-call,4814:producer-set-return,4841:producer-get-call,4844:producer-get-return,$sleep:producer-sleep-call,$((sleep+3)):producer-sleep-return,4748:producer-yield-call,4751:producer-yield-return,3806:producer-coarse-sleep-call,3809:producer-coarse-sleep-return,$drain:producer-drain-sleep-call,$((drain+3)):producer-drain-sleep-return"
background=()
if [[ ${OPL_PHASE5_PROGRESS:-0} == 1 ]]; then
  # Launch the private silent process well before the player command, so
  # first observed progress is not confused with its initial module load.
  background=("OPL_CAPTURE_BACKGROUND=/d1/silentprog &" OPL_CAPTURE_SILENT_PROGRESS=1 OPL_CAPTURE_PLAY_AT=85)
fi
env SDL_VIDEODRIVER=dummy OPL_CAPTURE_DIR="$OPL_PHASE5_OUTPUT" "${background[@]}" \
  OPL_CAPTURE_COMMAND='/d1/cctopl -l 0 /h1/vgm/doom/11_I_Saw.vgm &' \
  OPL_CAPTURE_PRELOAD='load /d1/oplpkg' OPL_CAPTURE_GSHELL_AFTER=2 \
  OPL_CAPTURE_SECONDS="${OPL_PHASE5_SECONDS:-9}" \
  OPL_CAPTURE_DRIVER_CRC="$drivercrc" OPL_CAPTURE_DRIVER_SIZE="$driversize" \
  OPL_CAPTURE_IRQ_OFFSET="$irq" OPL_CAPTURE_APPEND_OFFSET=497 OPL_CAPTURE_OK_OFFSET=311 \
  OPL_CAPTURE_EXTRA="$extra" OPL_CAPTURE_USER_CRC="$usercrc" \
  OPL_CAPTURE_USER_SIZE="$usersize" OPL_CAPTURE_USER="$user" \
  "$OPL_PHASE5_MAME" coco3h -ramsize "${OPL_PHASE5_RAMSIZE:-2M}" -ext megamini -ext:megamini:slot4 fdc \
  -flop1 "$OPL_PHASE5_LAB/boot.dsk" -flop2 "$OPL_PHASE5_OUTPUT/test.dsk" \
  -hard1 "$OPL_PHASE5_LAB/eou.vhd" -hard2 "$OPL_PHASE5_LAB/tracks.vhd" \
  -rompath "$OPL_PHASE5_ROMPATH" -cfg_directory "$OPL_PHASE5_OUTPUT/cfg" \
  -nvram_directory "$OPL_PHASE5_OUTPUT/nvram" -video none -sound none \
  -skip_gameinfo -nothrottle -autoboot_script "${OPL_PHASE5_OBSERVER:-$PWD/mame/opl-sleep-capture.lua}" \
  -autoboot_delay 0 -seconds_to_run 160 > "$OPL_PHASE5_OUTPUT/run.log" 2>&1
python3 scripts/analyze-opl-cycles.py "$OPL_PHASE5_OUTPUT" > "$OPL_PHASE5_OUTPUT/summary.json"

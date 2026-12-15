#!/usr/bin/env bash
# Bare MAME host-injected regression; no writable guest disks are mounted.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE13_MAME:?isolated Phase 13 scaffold binary}"
: "${PHASE13_ROMPATH:?local ROM search path}"
: "${PHASE13_OUTPUT:?new absolute output directory}"
[[ $PHASE13_OUTPUT = /* && ! -e $PHASE13_OUTPUT ]]
mkdir -p "$PHASE13_OUTPUT"/{cfg,nvram}
env SDL_VIDEODRIVER=dummy "$PHASE13_MAME" coco3h -ramsize 2M \
 -ext megamini -ext:megamini:slot4 fdc -rompath "$PHASE13_ROMPATH" \
 -cfg_directory "$PHASE13_OUTPUT/cfg" -nvram_directory "$PHASE13_OUTPUT/nvram" \
 -video none -sound none -skip_gameinfo -nothrottle \
 -autoboot_script "$PWD/mame/phase13-mask-scaffold-audit.lua" \
 -autoboot_delay 0 -seconds_to_run 5 > "$PHASE13_OUTPUT/run.log" 2>&1
rg -q '^MASK SCAFFOLD PASS$' "$PHASE13_OUTPUT/run.log"
! rg -q '^FAIL ' "$PHASE13_OUTPUT/run.log"

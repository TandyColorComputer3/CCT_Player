#!/usr/bin/env bash
# Four isolated six-second diagnostic runs; caller supplies PRIVATE media.
# Never run with the supplied images mounted. No source music is committed.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${OPL_PHASE3_LAB:?absolute directory containing private boot.dsk, predecoded.dsk, eou.vhd, tracks.vhd}"
: "${OPL_PHASE3_OUTPUT:?new absolute output directory}"
: "${OPL_PHASE3_MAME:?absolute patched MAME binary}"
: "${OPL_PHASE3_ROMPATH:?MAME rompath}"
os9="${TOOLSHED_OS9:-os9}"
[[ $OPL_PHASE3_LAB = /* && $OPL_PHASE3_OUTPUT = /* && ! -e $OPL_PHASE3_OUTPUT ]]
mkdir -p "$OPL_PHASE3_OUTPUT"
for case in A B C D; do
  case "$case" in
    A) driver=scalar-12; player=build/oplpre; crc=7d546f; size=1402; irq=684; app=497; ok=311;;
    B) driver=pair-12; player=build/phase3/oplpre-pair; crc=999156; size=1512; irq=794; app=509; ok=323;;
    C) driver=scalar-16; player=build/oplpre; crc=d83014; size=1402; irq=684; app=497; ok=311;;
    D) driver=pair-16; player=build/phase3/oplpre-pair; crc=3cf52d; size=1512; irq=794; app=509; ok=323;;
  esac
  out="$OPL_PHASE3_OUTPUT/$case"; mkdir "$out"
  disk="$out/test.dsk"
  cp "$OPL_PHASE3_LAB/predecoded.dsk" "$disk"
  cat "build/phase3/$driver" build/opls > "$out/oplpkg"
  "$os9" del "$disk,oplpkg" "$disk,oplpre"
  "$os9" copy "$out/oplpkg" "$disk,oplpkg"
  "$os9" copy "$player" "$disk,oplpre"
  "$os9" attr -e -pe "$disk,oplpkg" "$disk,oplpre" > /dev/null
  env SDL_VIDEODRIVER=dummy OPL_CAPTURE_DIR="$out" \
    OPL_CAPTURE_COMMAND='/d1/oplpre &' OPL_CAPTURE_PRELOAD='load /d1/oplpkg' \
    OPL_CAPTURE_GSHELL_AFTER=2 OPL_CAPTURE_SECONDS=12 \
    OPL_CAPTURE_DRIVER_CRC="$crc" OPL_CAPTURE_DRIVER_SIZE="$size" \
    OPL_CAPTURE_IRQ_OFFSET="$irq" OPL_CAPTURE_APPEND_OFFSET="$app" \
    OPL_CAPTURE_OK_OFFSET="$ok" "$OPL_PHASE3_MAME" coco3h -ramsize 2M \
    -ext megamini -ext:megamini:slot4 fdc \
    -flop1 "$OPL_PHASE3_LAB/boot.dsk" -flop2 "$disk" \
    -hard1 "$OPL_PHASE3_LAB/eou.vhd" -hard2 "$OPL_PHASE3_LAB/tracks.vhd" \
    -rompath "$OPL_PHASE3_ROMPATH" -cfg_directory "$out/cfg" \
    -nvram_directory "$out/nvram" -video none -sound none -skip_gameinfo \
    -nothrottle -autoboot_script "$PWD/mame/opl-gshell-capture.lua" \
    -autoboot_delay 0 -seconds_to_run 110 > "$out/mame.log" 2>&1
  python3 scripts/analyze-opl-predecoded.py "$OPL_PHASE3_LAB/predecoded.dat" \
    "$out/events.csv" > "$out/result.json" || true
  python3 scripts/summarize-opl-phase2.py "$out/events.csv" > "$out/summary.json"
done

#!/usr/bin/env bash
# Private device-open probe with minimal driver storage and no audio access.
set -euo pipefail
cd "$(dirname "$0")/.."
disk=build/opl-tiny-probe.dsk
source "scripts/toolshed.sh"
assembler="${LWASM_BIN:-lwasm}"
if [[ -e "$disk" ]]; then
  echo "$disk already exists; move it aside before rebuilding" >&2
  exit 1
fi
mkdir -p build
"$assembler" --6309 --format=os9 --includedir=. \
  --define=EXPERIMENTAL_PSG --define=CLOCK_SCHEDULER --define=IRQ_STREAM \
  --define=OPL_IRQ --define=OPL_DIAG --define=OPL_OPEN_PROBE \
  --define=OPL_TINY_PROBE -o build/cctotny cct_os9.asm
"$assembler" --6309 --format=os9 --includedir=. \
  --define=OPL_DRIVER --define=OPL_OPEN_PROBE --define=OPL_TINY_PROBE \
  -o build/oplprbtiny tools/psgstream.asm
"$assembler" --6309 --format=os9 --includedir=. \
  --define=OPL_DRIVER --define=OPL_OPEN_PROBE --define=OPL_TINY_PROBE \
  -o build/opxt tools/psgs.asm
cat build/cctotny build/oplprbtiny build/opxt > build/cctotny-standalone
[[ $(wc -c < build/cctotny-standalone) -le 8192 ]] || {
  echo "Probe package exceeds one 8 KB module block" >&2
  exit 1
}
"$tool" format -ds -t40 -e -nOPLTINY "$disk"
"$tool" copy build/cctotny-standalone "$disk,cctotny"
"$tool" attr -e -pe "$disk,cctotny"
"$tool" copy build/opl3-quiet-tone.vgm "$disk,opl3.vgm"
"$tool" ident build/cctotny-standalone
"$tool" dir "$disk,"
echo "Created $disk; this probe has no IRQ or OPL writes."

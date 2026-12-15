#!/usr/bin/env bash
# Private, non-audio physical probe for the /opls open failure. No live media.
set -euo pipefail
cd "$(dirname "$0")/.."
disk=build/opl-open-probe.dsk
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
  -o build/cctoprb cct_os9.asm
"$assembler" --6309 --format=os9 --includedir=. \
  --define=OPL_DRIVER --define=OPL_OPEN_PROBE \
  -o build/oplprobe tools/psgstream.asm
"$assembler" --6309 --format=os9 --includedir=. \
  --define=OPL_DRIVER --define=OPL_OPEN_PROBE \
  -o build/opxp tools/psgs.asm
cat build/cctoprb build/oplprobe build/opxp > build/cctoprb-standalone
[[ $(wc -c < build/cctoprb-standalone) -le 8192 ]] || {
  echo "Probe package exceeds one 8 KB module block" >&2
  exit 1
}
"$tool" format -ds -t40 -e -nOPLPROBE "$disk"
"$tool" copy build/cctoprb-standalone "$disk,cctoprb"
"$tool" attr -e -pe "$disk,cctoprb"
"$tool" copy build/opl3-quiet-tone.vgm "$disk,opl3.vgm"
"$tool" ident build/cctoprb-standalone
"$tool" dir "$disk,"
echo "Created $disk; this probe never registers IRQs or writes OPL ports."

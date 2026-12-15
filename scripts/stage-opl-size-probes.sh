#!/usr/bin/env bash
# Three silent, private probes for the physical IOMan driver-storage threshold.
set -euo pipefail
cd "$(dirname "$0")/.."
disk=build/opl-size-probes.dsk
source "scripts/toolshed.sh"
assembler="${LWASM_BIN:-lwasm}"
if [[ -e "$disk" ]]; then
  echo "$disk already exists; move it aside before rebuilding" >&2
  exit 1
fi
[[ -f build/opl3-quiet-tone.vgm ]] || {
  echo "Missing tone fixture; run bash scripts/build-irq-stream.sh" >&2
  exit 1
}
mkdir -p build
"$tool" format -ds -t40 -e -nOPLSIZES "$disk"
for pages in 6 5 4; do
  common=(--6309 --format=os9 --includedir=. \
    --define=OPL_OPEN_PROBE --define=OPL_TINY_PROBE \
    "--define=OPL_PROBE_${pages}")
  "$assembler" "${common[@]}" \
    --define=EXPERIMENTAL_PSG --define=CLOCK_SCHEDULER \
    --define=IRQ_STREAM --define=OPL_IRQ --define=OPL_DIAG \
    -o "build/cctop${pages}" cct_os9.asm
  "$assembler" "${common[@]}" --define=OPL_DRIVER \
    -o "build/oplprb${pages}" tools/psgstream.asm
  "$assembler" "${common[@]}" --define=OPL_DRIVER \
    -o "build/opx${pages}" tools/psgs.asm
  cat "build/cctop${pages}" "build/oplprb${pages}" "build/opx${pages}" \
    > "build/cctop${pages}-standalone"
  [[ $(wc -c < "build/cctop${pages}-standalone") -le 8192 ]] || {
    echo "Probe $pages package exceeds one 8 KB module block" >&2
    exit 1
  }
  "$tool" copy "build/cctop${pages}-standalone" "$disk,cctop${pages}"
  "$tool" attr -e -pe "$disk,cctop${pages}"
  "$tool" ident "build/cctop${pages}-standalone"
done
"$tool" copy build/opl3-quiet-tone.vgm "$disk,opl3.vgm"
"$tool" dir "$disk,"
echo "Created $disk; all three probes are silent and have no IRQ registration."

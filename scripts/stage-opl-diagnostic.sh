#!/usr/bin/env bash
# Build a private one-block OPL diagnostic package; leave physical media alone.
set -euo pipefail
cd "$(dirname "$0")/.."
disk=build/opl-hardware-diagnostic.dsk
source "scripts/toolshed.sh"
assembler="${LWASM_BIN:-lwasm}"
if [[ -e "$disk" ]]; then
  echo "$disk already exists; move it aside before rebuilding" >&2
  exit 1
fi
for name in oplstream opls opl3-quiet-tone.vgm; do
  [[ -f "build/$name" ]] || { echo "Missing build/$name; run bash scripts/build-irq-stream.sh" >&2; exit 1; }
done
"$assembler" --6309 --format=os9 --includedir=. \
  --define=EXPERIMENTAL_PSG --define=CLOCK_SCHEDULER --define=IRQ_STREAM \
  --define=OPL_IRQ --define=OPL_DIAG -o build/cctodbg cct_os9.asm
cat build/cctodbg build/oplstream build/opls > build/cctodbg-standalone
[[ $(wc -c < build/cctodbg-standalone) -le 8192 ]] || {
  echo "Diagnostic package exceeds one 8 KB system block" >&2
  exit 1
}
"$tool" format -ds -t40 -e -nOPLDIAG "$disk"
"$tool" copy build/cctodbg-standalone "$disk,cctodbg"
"$tool" attr -e -pe "$disk,cctodbg"
"$tool" copy build/opl3-quiet-tone.vgm "$disk,opl3.vgm"
"$tool" ident build/cctodbg-standalone
"$tool" dir "$disk,"
echo "Created $disk for optional manual transfer; no physical media changed."

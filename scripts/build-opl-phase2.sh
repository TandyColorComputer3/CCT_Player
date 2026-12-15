#!/usr/bin/env bash
# Build quarantined diagnostics only; do not overwrite production modules or disks.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
assembler="${LWASM_BIN:-lwasm}"
for priority in 0 139 145 160; do
  args=()
  name=oplpre
  if (( priority )); then
    args+=("--define=DIAG_PRIORITY=$priority")
    name="oplpre-$priority"
  fi
  "$assembler" --6309 --format=os9 --includedir=. "${args[@]}" \
    -o "build/$name" tools/opl-predecoded-probe.asm
done
for kind in yield priority_yield; do
  args=(--define=DIAG_YIELD=255 --define=DIAG_RETRY=1)
  if [[ $kind == priority_yield ]]; then args+=(--define=DIAG_PRIORITY=160); fi
  "$assembler" --6309 --format=os9 --includedir=. "${args[@]}" \
    -o "build/oplpre-$kind" tools/opl-predecoded-probe.asm
done
"$assembler" --6309 --format=os9 --includedir=. \
  --define=EXPERIMENTAL_PSG --define=CLOCK_SCHEDULER --define=IRQ_STREAM \
  --define=OPL_IRQ --define=OPL_PRIORITY_DIAG --define=OPL_FAST_YIELD_DIAG \
  --symbols --list=build/cctopl-priority-diag.lst \
  -o build/cctopl-priority-diag cct_os9.asm
echo 'Diagnostic modules built under build/; no disk images modified.'

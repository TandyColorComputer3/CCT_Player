#!/usr/bin/env bash
# Experimental diagnostics only; no production package or media is changed.
set -euo pipefail
cd "$(dirname "$0")/.."
a="${LWASM_BIN:-lwasm}"
mkdir -p build/phase3
for budget in 12 16; do
  for kind in scalar pair; do
    flags=()
    if [[ $kind == pair ]]; then flags+=(--define=OPL_PAIR_DIAG); fi
    "$a" --6309 --format=os9 --includedir=. --define=OPL_DRIVER \
      "--define=IRQ_BUDGET=$budget" "${flags[@]}" --symbols \
      "--list=build/phase3/$kind-$budget.lst" \
      -o "build/phase3/$kind-$budget" tools/psgstream.asm
  done
done
"$a" --6309 --format=os9 --includedir=. --define=DIAG_PAIR \
  -o build/phase3/oplpre-pair tools/opl-predecoded-probe.asm
echo 'Built experimental drivers and predecoded pair probe in build/phase3.'

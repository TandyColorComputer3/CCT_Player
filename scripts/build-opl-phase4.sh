#!/usr/bin/env bash
# Research-only player; no production module or disk image is overwritten.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/phase4
"${LWASM_BIN:-lwasm}" --6309 --format=os9 --includedir=. \
  --define=EXPERIMENTAL_PSG --define=CLOCK_SCHEDULER --define=IRQ_STREAM \
  --define=OPL_IRQ --define=OPL_RECHECK_DIAG --symbols \
  --list=build/phase4/cctopl-recheck.lst \
  -o build/phase4/cctopl-recheck cct_os9.asm
echo 'Built experimental player in build/phase4; no media changed.'

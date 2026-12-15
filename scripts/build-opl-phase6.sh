#!/usr/bin/env bash
# Research transport modules only; no production binary or disk is touched.
set -euo pipefail
cd "$(dirname "$0")/.."
a="${LWASM_BIN:-lwasm}"
mkdir -p build/phase6
"$a" --6309 --format=os9 --includedir=. --symbols \
  --list=build/phase6/blockcopy-driver-v2.lst -o build/phase6/blockcopy-driver-v2 tools/block-copy-probe-driver.asm
"$a" --6309 --format=os9 --includedir=. -o build/phase6/bcp tools/block-copy-probe-desc.asm
"$a" --6309 --format=os9 --includedir=. --symbols \
  --list=build/phase6/blockprobe-v2.lst -o build/phase6/blockprobe-v2 tools/block-copy-probe.asm
echo 'Built isolated Phase 6 transport modules; no audio driver or media changed.'

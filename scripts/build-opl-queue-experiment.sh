#!/usr/bin/env bash
# Research only: never overwrite a production package or an existing disk.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
a="${LWASM_BIN:-lwasm}"
source "scripts/toolshed.sh"
for n in 512 768 1024; do
  "$a" --6309 --format=os9 --includedir=. --define=OPL_DRIVER \
    --define="OPL_QUEUE_$n" --define=IRQ_BUDGET=12 --symbols \
    --list="build/oplstream-$n.lst" -o "build/oplstream-$n" tools/psgstream.asm
  cat build/cctopl "build/oplstream-$n" build/opls > "build/cctopl-$n-standalone"
  if [ "$(wc -c < "build/cctopl-$n-standalone")" -gt 8192 ]; then
    echo "Experimental $n package exceeds one 8 KiB module block" >&2
    exit 1
  fi
  "$tool" ident "build/cctopl-$n-standalone"
done

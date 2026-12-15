#!/usr/bin/env bash
# Research modules only. Existing players, drivers and media are untouched.
set -euo pipefail
cd "$(dirname "$0")/.."
a="${LWASM_BIN:-lwasm}"
mkdir -p build/phase5
"$a" --6309 --format=os9 --includedir=. --define=EXPERIMENTAL_PSG \
  --define=CLOCK_SCHEDULER --define=IRQ_STREAM --define=OPL_IRQ \
  --define=OPL_DEADLINE_DIAG --symbols --list=build/phase5/cctdeadline.lst \
  -o build/phase5/cctdeadline cct_os9.asm
"$a" --6309 --format=os9 --includedir=. --define=OPL_DRIVER \
  --define=IRQ_BUDGET=12 --define=OPL_DEADLINE_DIAG --symbols \
  --list=build/phase5/opldeadline.lst -o build/phase5/opldeadline tools/psgstream.asm
"$a" --6309 --format=os9 --includedir=. --symbols \
  --list=build/phase5/silentprog.lst -o build/phase5/silentprog tools/silent-progress.asm
"$a" --6309 --format=os9 --includedir=. --define=DIAG_DEADLINE --symbols \
  --list=build/phase5/predeadline.lst -o build/phase5/predeadline tools/opl-predecoded-probe.asm
"$a" --6309 --format=os9 --includedir=. --define=DIAG_DEADLINE --define=DIAG_PAIR --symbols \
  --list=build/phase5/prepairdeadline.lst -o build/phase5/prepairdeadline tools/opl-predecoded-probe.asm
"$a" --6309 --format=os9 --includedir=. --define=OPL_DRIVER --define=IRQ_BUDGET=12 \
  --define=OPL_DEADLINE_DIAG --define=OPL_PAIR_DIAG --symbols \
  --list=build/phase5/oplpairdeadline.lst -o build/phase5/oplpairdeadline tools/psgstream.asm
echo 'Built diagnostic modules in build/phase5; no disk images changed.'

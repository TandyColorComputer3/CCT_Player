#!/usr/bin/env bash
# Builds isolated experiment only; never stages or modifies mounted media.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE10_WINDOW_VGM:?private local 21_Inter.vgm file}"
a=${LWASM_BIN:-lwasm}
bash scripts/build-phase7.sh > /dev/null
bash scripts/build-phase8-consumer.sh > /dev/null
mkdir -p build/phase10
python3 scripts/build-phase10-adaptive.py "$PHASE10_WINDOW_VGM"
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase10/adaptive.lst -o build/phase10/adaptive build/phase10/adaptive.asm
cat build/phase10/adaptive build/phase8/desc > build/phase10/adaptive-pkg
python3 - <<'PY'
from pathlib import Path
s=Path('tools/opl-consumer-test.asm').read_text()
old='        ldb #$81\n        os9 I$SetStt'
new='        ldx #300\n        os9 F$Sleep\n        bcs FailClose\n        lda Path,u\n'+old
assert s.count(old)==1
Path('build/phase10/background-test.asm').write_text(s.replace(old,new))
PY
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase10/background-test.lst -o build/phase10/background-test build/phase10/background-test.asm
"$a" --6309 --format=os9 --includedir=. -o build/phase10/silentprog tools/silent-progress.asm
"${TOOLSHED_OS9:-$HOME/Documents/Coding/toolshed-2.2/build/unix/os9/os9}" ident build/phase10/adaptive build/phase10/background-test build/phase10/silentprog

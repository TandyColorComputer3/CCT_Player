#!/usr/bin/env bash
# Research only. Local source tracks and generated derivatives remain private.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PHASE9_BURST_VGM:?local 07_On_th.vgm input}"
: "${PHASE9_WINDOW_VGM:?local 21_Inter.vgm input}"
a=${LWASM_BIN:-lwasm}
bash scripts/build-phase7.sh > /dev/null
bash scripts/build-phase8-consumer.sh > /dev/null
mkdir -p build/phase9
python3 scripts/build-phase9-guard.py
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase9/guard-driver.lst -o build/phase9/guard-driver build/phase9/guard-driver.asm
cat build/phase9/guard-driver build/phase7/roll-desc > build/phase9/guard-pkg
python3 - <<'PY'
from pathlib import Path
s=Path('tools/opl-consumer-test.asm').read_text()
old='        ldb #$81\n        os9 I$SetStt'
new='        ldx #60\n        os9 F$Sleep\n        bcs FailClose\n        lda Path,u\n'+old
assert s.count(old)==1
Path('build/phase9/burst-test.asm').write_text(s.replace(old,new))
PY
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase9/burst-test.lst -o build/phase9/burst-test build/phase9/burst-test.asm
for cap in 12 24; do
 python3 scripts/build-phase9-burst.py "$PHASE9_BURST_VGM" --cap "$cap"
 python3 scripts/build-phase9-window.py "$PHASE9_WINDOW_VGM" --cap "$cap"
 for kind in burst window; do
  "$a" --6309 --format=os9 --includedir=. --symbols --list="build/phase9/$kind-$cap.lst" -o "build/phase9/$kind-$cap" "build/phase9/$kind-$cap.asm"
  cat "build/phase9/$kind-$cap" build/phase8/desc > "build/phase9/$kind-pkg-$cap"
 done
done
"${TOOLSHED_OS9:-$HOME/Documents/Coding/toolshed-2.2/build/unix/os9/os9}" ident build/phase9/guard-driver build/phase9/burst-test build/phase9/burst-12 build/phase9/burst-24 build/phase9/window-12 build/phase9/window-24
python3 - <<'PY'
from pathlib import Path
s=Path('build/phase9/burst-test.asm').read_text()
assert s.count('ldx #60')==1
Path('build/phase9/background-test.asm').write_text(s.replace('ldx #60','ldx #300'))
PY
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase9/background-test.lst -o build/phase9/background-test build/phase9/background-test.asm

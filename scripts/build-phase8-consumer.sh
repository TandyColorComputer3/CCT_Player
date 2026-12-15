#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
a=${LWASM_BIN:-lwasm}
mkdir -p build/phase8
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase8/driver.lst -o build/phase8/driver tools/opl-consumer-bench.asm
"$a" --6309 --format=os9 --includedir=. -o build/phase8/desc tools/opl-consumer-bench-desc.asm
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase8/test.lst -o build/phase8/test tools/opl-consumer-test.asm
cat build/phase8/driver build/phase8/desc > build/phase8/obpkg
"${TOOLSHED_OS9:-$HOME/Documents/Coding/toolshed-2.2/build/unix/os9/os9}" ident build/phase8/driver build/phase8/desc build/phase8/test
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase8/own.lst -o build/phase8/own tools/rolling-ownership-probe.asm
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase8/exit.lst -o build/phase8/exit tools/rolling-exit-probe.asm
python3 scripts/build-phase8-delayed-queue.py
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase8/delayed-driver.lst -o build/phase8/delayed-driver build/phase8/delayed-driver.asm
cat build/phase8/delayed-driver build/phase7/roll-desc > build/phase8/delayed-pkg
python3 - <<'PY'
from pathlib import Path
s=Path('tools/opl-consumer-test.asm').read_text()
assert s.count('ldx #120') == 1
Path('build/phase8/long-test.asm').write_text(s.replace('ldx #120', 'ldx #600'))
PY
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase8/long-test.lst -o build/phase8/long-test build/phase8/long-test.asm

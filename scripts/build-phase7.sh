#!/usr/bin/env bash
# Isolated research modules; does not touch production or any mounted disk.
set -euo pipefail
cd "$(dirname "$0")/.."
a=${LWASM_BIN:-lwasm}
mkdir -p build/phase7
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase7/roll-driver.lst -o build/phase7/roll-driver tools/rolling-block-driver.asm
"$a" --6309 --format=os9 --includedir=. -o build/phase7/roll-desc tools/rolling-block-desc.asm
"$a" --6309 --format=os9 --includedir=. --symbols --list=build/phase7/roll-test.lst -o build/phase7/roll-test tools/rolling-block-probe.asm
cat build/phase7/roll-driver build/phase7/roll-desc > build/phase7/rollpkg
"${TOOLSHED_OS9:-$HOME/Documents/Coding/toolshed-2.2/build/unix/os9/os9}" ident build/phase7/roll-driver build/phase7/roll-desc build/phase7/roll-test

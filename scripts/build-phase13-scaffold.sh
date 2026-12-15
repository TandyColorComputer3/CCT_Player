#!/usr/bin/env bash
# Apply only in a disposable, already patched MAME 0.289 checkout.
# No original MAME executable or production player is overwritten.
set -euo pipefail
cd "$(dirname "$0")/.."
src=${1:?absolute path to disposable MAME checkout}
out=${2:?new absolute output path for scaffold binary}
[[ $src = /* && $out = /* && ! -e $out && ! -e $src/coco ]] || {
 echo 'Use an absolute disposable source directory with no coco binary and a new absolute output.' >&2; exit 1;
}
case "$src" in /private/tmp/*|"$PWD"/build/*) ;; *) echo 'Source must be a disposable checkout in /private/tmp or project build/.' >&2; exit 1;; esac
[[ $(git -C "$src" rev-parse HEAD) = f34f02505e32c1993c6a782b6814232cbfc74e36 ]]
git -C "$src" apply --reverse --check "$PWD/mame/megamini-mame0289.patch"
rg -q 'phase4_total_cycles' "$src/src/frontend/mame/luaengine.cpp" || {
 echo 'The isolated source must also contain the Phase 4 read-only cycle-counter patch.' >&2; exit 1;
}
git -C "$src" apply --check "$PWD/mame/phase13-irqmask-scaffold.patch"
git -C "$src" apply "$PWD/mame/phase13-irqmask-scaffold.patch"
make -C "$src" -j"${JOBS:-4}" SUBTARGET=coco SOURCES=src/mame/trs/coco3.cpp REGENIE=1 NOWERROR=1
cp "$src/coco" "$out"

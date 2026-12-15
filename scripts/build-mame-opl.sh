#!/usr/bin/env bash
# Apply the pinned MAME patch to a clean 0.289 checkout and build the CoCo target.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
source_dir="${1:?Usage: bash scripts/build-mame-opl.sh /path/to/clean/mame-0.289}"
expected=f34f02505e32c1993c6a782b6814232cbfc74e36
actual="$(git -C "$source_dir" rev-parse HEAD)"
if [ "$actual" != "$expected" ]; then
  echo "Expected MAME 0.289 commit $expected, found $actual" >&2
  exit 1
fi
patch="$root/mame/megamini-mame0289.patch"
if git -C "$source_dir" apply --reverse --check "$patch" 2>/dev/null; then
  echo 'Mega Mini patch is already applied.'
else
  git -C "$source_dir" apply --check "$patch"
  git -C "$source_dir" apply "$patch"
fi
make -C "$source_dir" -j"${JOBS:-8}" SUBTARGET=coco SOURCES=src/mame/trs/coco3.cpp REGENIE=1 NOWERROR=1

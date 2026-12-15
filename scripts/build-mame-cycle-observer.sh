#!/usr/bin/env bash
# Only use an isolated MAME checkout already containing the Mega Mini patch.
# This exposes a read-only CPU counter to Lua; it is not a production binary.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
source_dir="${1:?absolute path to isolated patched MAME source}"
output="${2:?new absolute path for diagnostic binary}"
[[ $source_dir = /* && $output = /* && ! -e "$output" ]]
[[ ! -e "$source_dir/coco" ]] || {
  echo 'Refusing to overwrite existing MAME binary; use an isolated checkout.' >&2
  exit 1
}
patch -d "$source_dir" -p1 --forward --batch < "$root/mame/phase4-cycle-counter.patch"
make -C "$source_dir" -j"${JOBS:-4}" SUBTARGET=coco \
  SOURCES=src/mame/trs/coco3.cpp NOWERROR=1
cp "$source_dir/coco" "$output"
echo "Built separate diagnostic binary: $output"

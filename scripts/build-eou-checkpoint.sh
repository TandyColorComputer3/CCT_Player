#!/bin/sh
# Reconstruct one research milestone without switching branches or touching media.
# Print just the source directory so callers can inspect the listing or modules.
set -eu
cd "$(dirname "$0")/.."
stage=${1:-handoff}
case "$stage" in
    base|207|246|bursts|gates|duration|cap|launch|handoff) ;;
    *) echo "Unknown checkpoint: $stage" >&2; exit 2 ;;
esac
mkdir -p build
out=$(mktemp -d "build/eou-$stage.XXXXXX")
cp tools/cct-eou-base/* os9.d rbf.d scf.d "$out/"
if [ "$stage" != base ]; then
    for patch in 207 246 bursts gates duration cap launch handoff; do
        git apply --no-index --directory="$out" "tools/cct-eou-$patch.patch"
        [ "$stage" != "$patch" ] || break
    done
fi
(cd "$out" && sh build.sh)
printf '%s\n' "$out"

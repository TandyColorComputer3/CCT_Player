#!/bin/sh
# Reconstruct one research milestone without switching branches or touching media.
# Print just the source directory so callers can inspect the listing or modules.
set -eu
cd "$(dirname "$0")/.."
stage=${1:-handoff}
target=$stage
case "$stage" in
    panel-v1|panel-v2) target=panel ;;
    base|207|246|bursts|gates|duration|cap|launch|handoff|panel) ;;
    *) echo "Unknown checkpoint: $stage" >&2; exit 2 ;;
esac
mkdir -p build
out=$(mktemp -d "build/eou-$stage.XXXXXX")
cp tools/cct-eou-base/* os9.d rbf.d scf.d "$out/"
if [ "$stage" != base ]; then
    for patch in 207 246 bursts gates duration cap launch handoff panel; do
        git apply --no-index --directory="$out" "tools/cct-eou-$patch.patch"
        [ "$target" != "$patch" ] || break
    done
fi
if [ "$stage" = panel ] || [ "$stage" = panel-v2 ]; then
    git apply --no-index --directory="$out" tools/cct-eou-navigation.patch
fi
if [ "$target" = panel ]; then
    cp tools/cct-window.inc tools/cctpanel.inc tools/cctbrowse.inc "$out/"
fi
if [ "$stage" = panel ]; then
    git apply --no-index --directory="$out" tools/cct-eou-opl-spacing.patch
    git apply --no-index --directory="$out" tools/cct-eou-display.patch
fi
(cd "$out" && sh build.sh)
printf '%s\n' "$out"

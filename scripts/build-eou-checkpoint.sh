#!/bin/sh
# Reconstruct one research milestone without switching branches or touching media.
# Print just the source directory so callers can inspect the listing or modules.
set -eu
cd "$(dirname "$0")/.."
# An archive may be unpacked under another checkout. Stop Git from
# using that parent's path prefix and silently skipping every patch.
GIT_CEILING_DIRECTORIES=$(dirname "$(pwd -P)")
export GIT_CEILING_DIRECTORIES
stage=${1:-handoff}
target=$stage
case "$stage" in
    panel-v1|panel-v2|finish|stay|edge|hold|skip|seek) target=panel ;;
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
if [ "$target" = panel ] && [ "$stage" != panel-v1 ]; then
    git apply --no-index --directory="$out" tools/cct-eou-navigation.patch
fi
if [ "$target" = panel ]; then
    cp tools/cct-window.inc tools/cctpanel.inc tools/cctbrowse.inc "$out/"
fi
if [ "$target" = panel ] && [ "$stage" != panel-v1 ] && [ "$stage" != panel-v2 ]; then
    git apply --no-index --directory="$out" tools/cct-eou-opl-spacing.patch
    git apply --no-index --directory="$out" tools/cct-eou-display.patch
fi
# Each interactive milestone builds on the previous one. Only finish
# changes service ownership. Seek also returns the clock byte in status A.
case "$stage" in
    finish|stay|edge|hold|skip|seek)
        cp tools/cctlifetime.inc "$out/"
        git apply --no-index --directory="$out" tools/cct-eou-lifetime.patch
        for patch in stay edge hold skip seek; do
            [ "$stage" != finish ] || break
            git apply --no-index --directory="$out" "tools/cct-eou-$patch.patch"
            [ "$stage" != "$patch" ] || break
        done
        ;;
esac
if [ "$stage" = seek ]; then cp tools/cctseek.inc "$out/"; fi
(cd "$out" && sh build.sh)
printf '%s\n' "$out"

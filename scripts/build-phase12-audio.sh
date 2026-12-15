#!/usr/bin/env bash
# Build against an existing local MAME source tree; no code is copied into repo.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${YMFM_SRC:?path to MAME 0.289 3rdparty/ymfm/src}"
mkdir -p build/phase12
"${CXX:-c++}" -O3 -std=c++17 -I"$YMFM_SRC" tools/phase12-ymfm-compare.cpp "$YMFM_SRC/ymfm_opl.cpp" "$YMFM_SRC/ymfm_adpcm.cpp" "$YMFM_SRC/ymfm_pcm.cpp" -o build/phase12/ymfm-compare

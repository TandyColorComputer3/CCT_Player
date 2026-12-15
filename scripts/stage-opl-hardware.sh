#!/usr/bin/env bash
# Make a private, generated OPL test disk; never change boot or CoCoSDC media.
set -euo pipefail
cd "$(dirname "$0")/.."
disk="${OPL_TEST_DISK:-build/opl-hardware-test.dsk}"
playlist="${OPL_PLAYLIST_SOURCE:-build/opl-mixed.m3u}"
source "scripts/toolshed.sh"
if [[ -e "$disk" ]]; then
  echo "$disk already exists; move it aside before rebuilding" >&2
  exit 1
fi
for name in cctopl-standalone cctstop opl3-quiet-tone.vgm opl3-bank1-quiet-tone.vgm opl3-stop-tone.vgm opl2-quiet-tone.vgm opl2-quiet-tone.cct opl-mixed.m3u opl3-audibility-tone.vgm opl2-audibility-tone.vgm opl3-sustain-tone.vgm opl3-bank1-sustain-tone.vgm opl2-sustain-tone.vgm opl3-sustain-stop.vgm; do
  [[ -f "build/$name" ]] || { echo "Missing build/$name; run bash scripts/build-irq-stream.sh" >&2; exit 1; }
done
[[ -f "$playlist" ]] || { echo "Missing playlist: $playlist" >&2; exit 1; }
"$tool" format -ds -t40 -e -nOPLTEST "$disk"
"$tool" copy build/cctopl-standalone "$disk,cctopl"
"$tool" attr -e -pe "$disk,cctopl"
"$tool" copy build/cctstop "$disk,cctstop"
"$tool" attr -e -pe "$disk,cctstop"
"$tool" copy build/opl3-quiet-tone.vgm "$disk,opl3.vgm"
"$tool" copy build/opl3-bank1-quiet-tone.vgm "$disk,opl3b.vgm"
"$tool" copy build/opl3-stop-tone.vgm "$disk,stop.vgm"
"$tool" copy build/opl2-quiet-tone.vgm "$disk,opl2.vgm"
"$tool" copy build/opl2-quiet-tone.cct "$disk,opl2.cct"
"$tool" copy "$playlist" "$disk,mixed.m3u"
"$tool" copy build/opl3-audibility-tone.vgm "$disk,aud3.vgm"
"$tool" copy build/opl2-audibility-tone.vgm "$disk,aud2.vgm"
"$tool" copy build/opl3-sustain-tone.vgm "$disk,sust3.vgm"
"$tool" copy build/opl3-bank1-sustain-tone.vgm "$disk,sust3b.vgm"
"$tool" copy build/opl2-sustain-tone.vgm "$disk,sust2.vgm"
"$tool" copy build/opl3-sustain-stop.vgm "$disk,sustop.vgm"
"$tool" dir "$disk,"
echo "Created $disk for optional manual transfer; no physical media changed."

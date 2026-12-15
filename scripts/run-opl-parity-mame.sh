#!/usr/bin/env bash
# Launch the Mega Mini parity disk using private, persistent working media.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
mame="${MAME_BIN:-$root/build/mame-0289-parity/coco}"
roms="${MAME_ROMPATH:-$root/build/parity-mame-roms;$HOME/Library/Application Support/Ample/roms}"
lab="$root/build/opl-parity-demo"
[[ -x "$mame" ]] || { echo "Mega Mini MAME executable missing: $mame" >&2; exit 1; }
for file in emulator/images/63EMU.DSK emulator/images/eou-working.vhd build/opl-parity-ready.dsk; do
  [[ -f "$file" ]] || { echo "Missing $file" >&2; exit 1; }
done
mkdir -p "$lab/cfg" "$lab/nvram"
if command -v lsof >/dev/null 2>&1; then
  for source in emulator/images/63EMU.DSK emulator/images/eou-working.vhd build/opl-parity-ready.dsk; do
    if lsof -t -- "$source" >/dev/null 2>&1; then
      echo "Source image is already open: $source" >&2; exit 1
    fi
  done
fi
[[ -e "$lab/boot.dsk" ]] || cp emulator/images/63EMU.DSK "$lab/boot.dsk"
[[ -e "$lab/eou.vhd" ]] || cp emulator/images/eou-working.vhd "$lab/eou.vhd"
[[ -e "$lab/test.dsk" ]] || cp build/opl-parity-ready.dsk "$lab/test.dsk"
if command -v lsof >/dev/null 2>&1; then
  for image in "$lab/boot.dsk" "$lab/eou.vhd" "$lab/test.dsk"; do
    if lsof -t -- "$image" >/dev/null 2>&1; then
      echo "Already mounted by another process: $image" >&2; exit 1
    fi
  done
fi
echo "At BASIC type DOS. In EOU: load /d1/clockpack"
echo "Then: /d1/cctopl -l 0 /d1/parity.vgm"
exec "$mame" coco3h -ramsize 2M -window -skip_gameinfo \
  -ext megamini -ext:megamini:slot4 fdc \
  -flop1 "$lab/boot.dsk" -flop2 "$lab/test.dsk" -hard1 "$lab/eou.vhd" \
  -rompath "$roms" -cfg_directory "$lab/cfg" -nvram_directory "$lab/nvram"

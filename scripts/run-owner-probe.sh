#!/usr/bin/env bash
# Research only. Make fresh private media and rebuild every module.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolshed.sh
out=${1:?new output directory}
mode=${2:?w, d, s, k or idle}
chip=${3:?o, p or g}
track=${4:?path to one local VGM or CCT}
variant=${5:-ring}
case "$mode" in w|d|s|idle) ;; k) [[ ${OWNER_LAYOUT:-} == paged ]] ;; *) exit 2;; esac
case "${OWNER_REPLAY_MODE:-w}" in w|d) ;; *) exit 2;; esac
case "$chip" in o|p|g) ;; *) exit 2;; esac
case "$variant" in ring|control) ;; *) exit 2;; esac
layout=${OWNER_LAYOUT:-demand}
case "$layout" in demand|bundle|boot|paged) ;; *) exit 2;; esac
case "${OWNER_BLOCKS:-2}" in 1|2) ;; *) exit 2;; esac
timing=${OWNER_TIMING:-nominal}
# The dense IRQ test changes only the low-placement driver. Keep the
# existing assisted producer and both queue banks for a matched control.
dense=0
if [[ $timing == dense ]]; then
  [[ $layout == paged && ${OWNER_LOW:-0} == 1 && ${OWNER_BLOCKS:-2} == 2 ]] || exit 2
  dense=1
  timing=assist
fi
case "$timing" in
  nominal) ;;
  calibrated|prime|cache|assist) [[ ($layout == boot || $layout == paged) && $variant == ring && $chip == o ]] || exit 2 ;;
  *) exit 2 ;;
esac
[[ -f "$track" && ! -e "$out" ]]
# -l 0 disables loops. A playlist could still advance to another file.
if head -c 7 "$track" | LC_ALL=C grep -aq '^#EXTM3U'; then
  echo "Use a single VGM or CCT file for this experiment." >&2
  exit 2
fi
mkdir -p "$out"
out=$(cd "$out" && pwd)
media=${OWNER_MEDIA:-emulator/images}
cp "$media/63EMU.DSK" "$out/boot.dsk"
cp "$media/eou-working.vhd" "$out/eou.vhd"
image="$out/test.vhd"
cp "$out/eou.vhd" "$image"
"$tool" copy "$track" "$image,song"
if [[ ${OWNER_WARMUP:-0} == 1 ]]; then
  [[ ($layout == boot || $layout == paged) && $chip == o && $mode == d ]]
  python3 scripts/make-opl-parity-song.py "$out/parity.vgm"
  "$tool" copy "$out/parity.vgm" "$image,parity"
fi
assemble() {
  local name=$1 src=$2
  shift 2
  "${LWASM_BIN:-lwasm}" --6309 --format=os9 --includedir=. --symbols \
    --list="$out/$name.lst" -o "$out/$name" "$src" "$@"
}
hold=${OWNER_HOLD_TICKS:-361}
[[ $hold =~ ^[1-9][0-9]{0,4}$ && $hold -le 65535 ]] || exit 2
launcher=("--define=HOLD_TICKS=$hold")
if [[ $layout != bundle ]]; then launcher+=(--define=DEMAND); fi
if [[ $layout == paged ]]; then launcher+=(--define=OPL_PAGED); fi
if [[ ${OWNER_LOW:-0} == 1 ]]; then
  [[ $layout == paged ]] || exit 2
  launcher+=(--define=OPL_LOW)
fi
if [[ ${OWNER_REPEAT:-0} == 1 ]]; then
  [[ $layout == paged && ${OWNER_WARMUP:-0} != 1 ]]
  launcher+=(--define=OPL_REPEAT)
fi
assemble launcher tools/playback-owner-probe.asm "${launcher[@]}"
player=(--define=EXPERIMENTAL_PSG --define=CLOCK_SCHEDULER --define=IRQ_STREAM)
opl=(--define=OPL_IRQ)
if [[ $dense == 1 ]]; then budget=${OWNER_BUDGET:-26}; else budget=${OWNER_BUDGET:-12}; fi
case "$dense:$budget" in
  0:12|0:16|1:16|1:26) ;;
  *) echo 'Use 16 or 26 for dense timing, 12 or 16 otherwise.' >&2; exit 2 ;;
esac
queue=(--define=OPL_DRIVER "--define=IRQ_BUDGET=$budget")
if [[ $dense == 1 ]]; then queue+=(--define=OPL_DENSE); fi
if [[ ${OWNER_QUIET:-0} == 1 ]]; then
  [[ $dense == 1 ]] || exit 2
  queue+=(--define=OPL_QUIET)
fi
if [[ ${OWNER_PARK:-0} == 1 ]]; then
  [[ ${OWNER_QUIET:-0} == 1 ]] || exit 2
  queue+=(--define=OPL_WORKER_WAIT)
  opl+=(--define=OPL_WORKER_WAIT)
fi
if [[ $timing != nominal ]]; then
  opl+=(--define=OPL_MEASURED_NTSC)
fi
if [[ $timing == prime || $timing == cache || $timing == assist ]]; then
  opl+=(--define=OPL_PRIME)
  queue+=(--define=OPL_PRIME)
fi
if [[ $timing == cache || $timing == assist ]]; then queue+=(--define=OPL_READ_CACHE); fi
if [[ $timing == assist ]]; then
  opl+=(--define=OPL_ASSIST)
  queue+=(--define=OPL_ASSIST)
fi
if [[ "$variant" == ring ]]; then
  opl+=(--define=OPL_BLOCK_RING)
  queue+=(--define=OPL_BLOCK_RING)
  if [[ ($layout == boot || $layout == paged) && ${OWNER_BLOCKS:-2} == 2 ]]; then
    queue+=(--define=OPL_TWO_BLOCKS)
  fi
fi
if [[ $layout == paged ]]; then
  [[ $variant == ring && $chip == o ]]
  opl+=(--define=OPL_PAGED)
  queue+=(--define=OPL_PAGED)
  if [[ ${OWNER_LOW:-0} == 1 ]]; then queue+=(--define=OPL_LOW); fi
  if [[ ${OWNER_FAIL_VIRQ:-0} == 1 ]]; then queue+=(--define=IRQ_FAIL_VIRQ); fi
fi
assemble cctopl cct_os9.asm "${player[@]}" "${opl[@]}"
assemble cctirq cct_os9.asm "${player[@]}"
assemble cctgmc cct_os9.asm "${player[@]}" --define=GMC_IRQ
assemble oplstream tools/psgstream.asm "${queue[@]}"
assemble opls tools/psgs.asm "${queue[@]}"
assemble gmcstream tools/psgstream.asm --define=GMC_DRIVER
assemble gmcs tools/psgs.asm --define=GMC_DRIVER
assemble psgstream tools/psgstream.asm
assemble psgs tools/psgs.asm
if [[ ${OWNER_ACTION:-} == counter ]]; then
  assemble cctcount tools/cctcounter.asm
  "$tool" copy "$out/cctcount" "$image,cctcount"
  "$tool" attr -e -pe "$image,cctcount"
fi
if [[ $layout == boot ]]; then
  # Only the new disposable copy changes. The kernel track is untouched.
  "$tool" copy "$out/boot.dsk,OS9Boot" "$out/stock"
  cat "$out"/{stock,oplstream,opls} > "$out/OS9Boot"
  "$tool" gen -b="$out/OS9Boot" "$out/boot.dsk"
  "$tool" copy "$out/boot.dsk,OS9Boot" "$out/readback"
  cmp "$out/OS9Boot" "$out/readback"
  # CoCo track 34, 18 sectors of 256 bytes. Verify the entire kernel track.
  cmp <(dd if="$media/63EMU.DSK" bs=4608 skip=34 count=1 2>/dev/null) \
      <(dd if="$out/boot.dsk" bs=4608 skip=34 count=1 2>/dev/null)
  "$tool" ident "$out/oplstream" >> "$out/ident.txt"
  "$tool" ident "$out/opls" >> "$out/ident.txt"
fi
if [[ $layout != bundle ]]; then
  cp "$out/launcher" "$out/ownerprobe"
  if [[ $layout == paged ]]; then
    # The launcher supplies the short-lived SCF installer at worker startup.
    cat "$out/oplstream" "$out/opls" >> "$out/ownerprobe"
    [[ $(wc -c < "$out/ownerprobe") -le 8192 ]]
  fi
  for pair in cctopl:opl cctirq:psg cctgmc:gmc; do
    player_name=${pair%:*}
    device=${pair#*:}
    if [[ ($layout == boot || $layout == paged) && $device == opl ]]; then
      cp "$out/$player_name" "$out/$player_name.pack"
    else
      cat "$out/$player_name" "$out/${device}stream" "$out/${device}s" > "$out/$player_name.pack"
    fi
    [[ $(wc -c < "$out/$player_name.pack") -le 8192 ]]
    "$tool" ident "$out/$player_name.pack" >> "$out/ident.txt"
    "$tool" copy "$out/$player_name.pack" "$image,$player_name"
    "$tool" attr -e -pe "$image,$player_name"
  done
else
  # Negative control with all system modules in the first physical block.
  cat "$out"/{launcher,oplstream,opls,gmcstream,gmcs,psgstream,psgs,cctopl,cctirq,cctgmc} > "$out/ownerprobe"
fi
"$tool" ident "$out/ownerprobe" >> "$out/ident.txt"
[[ $(grep -c '(Good)' "$out/ident.txt") == 10 ]]
"$tool" copy "$out/ownerprobe" "$image,ownerprobe"
"$tool" attr -e -pe "$image,ownerprobe"
export SDL_VIDEODRIVER=dummy OWNER_OUT="$out" OWNER_MODE="$mode" OWNER_CHIP="$chip"
audio=(-sound none)
if [[ ${OWNER_WAV:-0} == 1 ]]; then audio+=(-wavwrite "$out/audio.wav"); fi
roms="${MAME_ROMPATH:-$PWD/build/parity-mame-roms;$HOME/Library/Application Support/Ample/roms}"
"${MAME_BIN:-build/mame-0289-parity/coco}" coco3h -ramsize "${OWNER_RAM:-2M}" \
  -ext megamini -ext:megamini:slot4 fdc -ext:megamini:slot1 gmc -ext:megamini:slot2 ccpsg \
  -flop1 "$out/boot.dsk" -hard1 "$out/eou.vhd" -hard2 "$image" \
  -rompath "$roms" -cfg_directory "$out/cfg" -nvram_directory "$out/nvram" \
  -video none "${audio[@]}" -skip_gameinfo -nothrottle -autoboot_delay 0 \
  -autoboot_script "$PWD/mame/owner-probe.lua" -seconds_to_run "${OWNER_SECONDS:-105}" \
  > "$out/run.log" 2>&1
grep -q 'OWNER CAPTURE COMPLETE' "$out/run.log"
if [[ $layout != boot ]]; then
  cmp "$media/63EMU.DSK" "$out/boot.dsk"
  # EOU writes metadata on the guest system drive. Compare startup content.
  "$tool" copy "$media/eou-working.vhd,startup" "$out/startup.before"
  "$tool" copy "$out/eou.vhd,startup" "$out/startup.after"
  cmp "$out/startup.before" "$out/startup.after"
fi

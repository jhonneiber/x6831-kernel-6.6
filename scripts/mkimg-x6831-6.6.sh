#!/usr/bin/env bash
# Empaqueta Image.gz + mt6768.dtb sobre el boot.img v2 stock de x6831 (offsets verificados)
# Uso: bash scripts/mkimg-x6831-6.6.sh <base_boot.img> <Image.gz> <mt6768.dtb> <out_boot.img>
set -euo pipefail
BASE=$1 KERNEL=$2 DTB=$3 OUTIMG=$4
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

unpack_bootimg --boot_img "$BASE" --out "$WORK/base" > "$WORK/info"
field() { sed -n "s/^$1: //p" "$WORK/info"; }

mkbootimg \
  --header_version 2 \
  --kernel "$KERNEL" \
  --ramdisk "$WORK/base/ramdisk" \
  --dtb "$DTB" \
  --base 0x40078000 \
  --pagesize 2048 \
  --kernel_offset 0x00008000 \
  --ramdisk_offset 0x07c08000 \
  --tags_offset 0x0bc08000 \
  --dtb_offset 0x0bc08000 \
  --os_version "$(field 'os version')" \
  --os_patch_level "$(field 'os patch level')" \
  --board "" \
  --cmdline "$(field 'command line args') ignore_loglevel panic=10" \
  -o "$OUTIMG"

ls -lh "$OUTIMG"

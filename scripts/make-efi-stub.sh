#!/bin/sh
# 用 Linux EFI Stub + objcopy 制作固件可直接执行的 BOOTX64.EFI
# 用法：
#   磁盘版：make-efi-stub.sh <bzImage> <cmdline 文件> <输出 EFI>
#   live版：make-efi-stub.sh <bzImage> <cmdline 文件> <输出 EFI> <initramfs>
set -eu

KERNEL="$1"
CMDLINE="$2"
OUT="$3"
INITRD="${4:-}"

ARGS="
  --add-section .cmdline=$CMDLINE --change-section-vma .cmdline=0x30000
  --add-section .linux=$KERNEL --change-section-vma .linux=0x2000000
"

if [ -n "$INITRD" ]; then
    ARGS="$ARGS --add-section .initrd=$INITRD --change-section-vma .initrd=0x3000000"
fi

# shellcheck disable=SC2086
objcopy $ARGS "$KERNEL" "$OUT"
chmod 755 "$OUT"

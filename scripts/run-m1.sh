#!/usr/bin/env bash
# M1：用 NiuziOs 自研内核 + M0 的 initramfs 启动，验证 uname 版本后缀
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KERNEL="$ROOT/build/bzImage-niuzios"
INITRD="$ROOT/build/initramfs.cpio.gz"

if [[ ! -f "$KERNEL" ]]; then
    echo "缺少自研内核，请先运行: scripts/build-kernel.sh" >&2
    exit 1
fi
if [[ ! -f "$INITRD" ]]; then
    echo "缺少 initramfs，请先运行: scripts/build-m0.sh" >&2
    exit 1
fi

# 手动体验时去掉 timeout 15
docker run --rm -v "$ROOT/build:/out" niuzios-builder:m0 \
    timeout 15 qemu-system-x86_64 \
    -kernel /out/bzImage-niuzios \
    -initrd /out/initramfs.cpio.gz \
    -append "console=ttyS0 quiet panic=1" \
    -m 512M \
    -nographic \
    -no-reboot || true

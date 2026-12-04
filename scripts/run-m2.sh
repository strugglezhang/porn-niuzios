#!/usr/bin/env bash
# M2：从磁盘镜像引导 NiuziOs（不再使用 -kernel/-initrd，走完整 BIOS→MBR→extlinux→内核 链路）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DISK="$ROOT/build/niuzios-disk.img"

if [[ ! -f "$DISK" ]]; then
    echo "缺少磁盘镜像，请先运行: scripts/build-disk.sh" >&2
    exit 1
fi

# 验证用 30 秒自动退出；手动体验删掉 timeout 30，登录后 poweroff 关机
docker run --rm -v "$ROOT/build:/out" niuzios-builder:m0 \
    timeout 30 qemu-system-x86_64 \
    -drive file=/out/niuzios-disk.img,format=raw,if=virtio \
    -m 512M \
    -nographic \
    -no-reboot || true

#!/usr/bin/env bash
# 从 live ISO 启动 NiuziOs（带 virtio 用户态网络），可在里面执行 niuzi-install /dev/vda
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/build/niuzios-live.iso"

[[ -f "$ISO" ]] || { echo "缺少 ISO，请先运行 scripts/build-iso.sh" >&2; exit 1; }

# 可选第二块磁盘用于安装：-drive file=build/target.img,if=virtio
docker run --rm -v "$ROOT/build:/out" niuzios-builder:m0 \
    timeout 60 qemu-system-x86_64 \
    -cdrom /out/niuzios-live.iso \
    -boot d \
    -m 768M \
    -netdev user,id=n0 \
    -device virtio-net-pci,netdev=n0 \
    -nographic -no-reboot || true

#!/usr/bin/env sh
# 构建 BIOS+UEFI 双引导 NiuziOs 磁盘镜像 build/niuzios-disk.img
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="niuzios-builder:m0"

[ -f "$ROOT/build/bzImage-niuzios" ] || {
    echo "缺少自研内核，请先运行: scripts/build-kernel.sh" >&2
    exit 1
}

echo "==> [1/2] 特权容器中组装根文件系统并写入双引导磁盘"
docker run --rm --privileged \
    -e DISK_SIZE_MB=640 \
    -v "$ROOT/build:/out" \
    -v "$ROOT/rootfs:/overlay:ro" \
    -v "$ROOT/src:/src:ro" \
    -v "$ROOT/scripts:/scripts:ro" \
    "$IMAGE" \
    sh /scripts/disk-build-inner.sh

echo "==> [2/2] 完成：$ROOT/build/niuzios-disk.img"
echo "    BIOS/UEFI 均可启动；验收: scripts/test-uefi.sh / test-m5m6.sh"

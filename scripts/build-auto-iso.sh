#!/usr/bin/env sh
# 构建自动安装 ISO：启动后自动把系统装到 /dev/vda 并关机
# 产物：build/niuzios-autoinstall.iso
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="niuzios-builder:m0"

echo "==> [1/2] 容器内组装 autoinstall live ISO"
docker run --rm \
    -e AUTOINSTALL=1 \
    -v "$ROOT/build:/out" \
    -v "$ROOT/rootfs:/overlay:ro" \
    -v "$ROOT/src:/src:ro" \
    -v "$ROOT/scripts:/scripts:ro" \
    "$IMAGE" \
    sh /scripts/iso-build-inner.sh

echo "==> [2/2] 完成：$ROOT/build/niuzios-autoinstall.iso"
echo "    虚拟机挂载此 ISO 并挂一块 ≥640MB 磁盘，开机即自动安装"

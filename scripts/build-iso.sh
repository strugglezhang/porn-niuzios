#!/usr/bin/env sh
# 构建 BIOS+UEFI 双引导 NiuziOs live ISO
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="niuzios-builder:m0"

[ -f "$ROOT/build/bzImage-live" ] || {
    echo "缺少自研内核，请先运行: scripts/build-kernel.sh" >&2
    exit 1
}

echo "==> [1/2] 容器内组装 live 根文件系统并制作混合 ISO"
docker run --rm \
    -v "$ROOT/build:/out" \
    -v "$ROOT/rootfs:/overlay:ro" \
    -v "$ROOT/src:/src:ro" \
    -v "$ROOT/scripts:/scripts:ro" \
    "$IMAGE" \
    sh /scripts/iso-build-inner.sh

echo "==> [2/2] 完成：$ROOT/build/niuzios-live.iso"
echo "    BIOS/UEFI 双启动；dd 到 U 盘即可作为安装介质"

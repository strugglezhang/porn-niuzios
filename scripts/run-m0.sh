#!/usr/bin/env bash
# M0：在 Docker 容器内用 QEMU(TCG 软件模拟) 启动 NiuziOs
# 不依赖本机安装 QEMU，跨 Intel/Apple 芯片可复现；15 秒后自动退出（验证用）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [[ ! -f "$ROOT/build/vmlinuz" || ! -f "$ROOT/build/initramfs.cpio.gz" ]]; then
    echo "缺少构建产物，请先运行: scripts/build-m0.sh" >&2
    exit 1
fi

# 手动体验时把 timeout 15 去掉，在 [niuzios] # 提示符里输入 poweroff 或 Ctrl-A X 退出
docker run --rm -v "$ROOT/build:/out" niuzios-builder:m0 \
    timeout 15 qemu-system-x86_64 \
    -kernel /out/vmlinuz \
    -initrd /out/initramfs.cpio.gz \
    -append "console=ttyS0 quiet panic=1" \
    -m 256M \
    -nographic \
    -no-reboot || true

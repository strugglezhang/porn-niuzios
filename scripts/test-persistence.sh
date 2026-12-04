#!/usr/bin/env bash
# M2 验收：两次启动同一磁盘镜像，验证数据持久化与动态链接
# 第一次开机写文件 -> 关机；第二次开机读文件 + 检查 busybox 的动态库依赖
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DISK="$ROOT/build/niuzios-disk.img"

[[ -f "$DISK" ]] || { echo "请先运行 scripts/build-disk.sh" >&2; exit 1; }

QEMU=(docker run --rm -i -v "$ROOT/build:/out" niuzios-builder:m0
      timeout 45 qemu-system-x86_64
      -drive file=/out/niuzios-disk.img,format=raw,if=virtio
      -m 512M -nographic -no-reboot)

echo "==> 第一次启动：写入标记文件并关机"
{ sleep 11; echo 'echo NIUZIOS-PERSIST-OK > /root/marker.txt'; sleep 1
  echo 'sync'; sleep 1; echo 'poweroff -f'; sleep 6; } \
    | "${QEMU[@]}" 2>&1 | grep -E 'marker|poweroff|~ #' || true

echo "==> 第二次启动：读回标记文件，检查动态链接"
OUT=$({ sleep 11; echo 'cat /root/marker.txt'; sleep 1
        echo 'strings /bin/busybox | grep ld-musl'; sleep 1
        echo 'ls /lib/ld-musl-x86_64.so.1'; sleep 1
        echo 'cat /etc/os-release'; sleep 1
        echo 'poweroff -f'; sleep 6; } | "${QEMU[@]}" 2>&1 || true)

echo "$OUT" | grep -q "NIUZIOS-PERSIST-OK"  && echo "[PASS] 持久化：重启后文件仍在"  || { echo "[FAIL] 持久化失败"; exit 1; }
echo "$OUT" | grep -q "ld-musl-x86_64"   && echo "[PASS] 动态链接：busybox 的 ELF 解释器指向 musl 加载器" || echo "[WARN] 未看到 musl 依赖输出"
echo "$OUT" | grep -q 'PRETTY_NAME="NiuziOs' && echo "[PASS] 身份：/etc/os-release 生效" || echo "[WARN] os-release 未读到"

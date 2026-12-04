#!/bin/sh
# 构建磁盘引导专用 initramfs（精简版，只含 busybox + findfs 找根逻辑）
# 用法：build-disk-initramfs.sh <输出路径> <busybox 来源根目录>
set -eu
OUT="$1"
SRC="${2:-/}"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bin" "$WORK/sbin" "$WORK/proc" "$WORK/sys" "$WORK/dev" "$WORK/newroot" "$WORK/etc"
mkdir -p "$WORK/lib"

# busybox 提供 sh/findfs/mount/switch_root/ls/sleep
if [ -f "$SRC/bin/busybox" ]; then
    cp "$SRC/bin/busybox" "$WORK/bin/busybox"
elif command -v busybox >/dev/null; then
    cp "$(command -v busybox)" "$WORK/bin/busybox"
else
    echo "找不到 busybox" >&2; exit 1
fi
chmod +x "$WORK/bin/busybox"

# busybox 动态链接 musl，必须把加载器和 libc 一起带上
if [ -f "$SRC/lib/ld-musl-x86_64.so.1" ]; then
    cp "$SRC/lib/ld-musl-x86_64.so.1" "$WORK/lib/"
elif [ -f /lib/ld-musl-x86_64.so.1 ]; then
    cp /lib/ld-musl-x86_64.so.1 "$WORK/lib/"
fi

# 建 busybox applet 软链
( cd "$WORK/bin" && for app in sh findfs mount switch_root ls sleep mknod cat echo; do
    ln -sf busybox "$app"; done )
ln -sf ../bin/busybox "$WORK/sbin/switch_root" 2>/dev/null || true

# 放启动脚本（来自已组装的目标 rootfs）
cp "$SRC/initramfs-disk/init" "$WORK/init"
chmod +x "$WORK/init"

# 打包为 gzip cpio
( cd "$WORK" && find . | cpio -o -H newc 2>/dev/null | gzip -9 ) > "$OUT"
echo "disk initramfs 生成: $OUT ($(du -h "$OUT" | cut -f1))"

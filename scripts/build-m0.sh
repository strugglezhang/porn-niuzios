#!/usr/bin/env bash
# M0：在 Docker 构建环境中制作最小 initramfs，并导出预编译内核
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="niuzios-builder:m0"

echo "==> [1/3] 构建构建环境镜像 $IMAGE"
docker build -t "$IMAGE" "$ROOT/docker"

echo "==> [2/3] 容器内制作 initramfs"
docker run --rm -v "$ROOT/build:/out" "$IMAGE" sh -eu -c '
set -e
R=/tmp/rootfs
rm -rf "$R"
mkdir -p "$R/bin" "$R/sbin" "$R/etc" "$R/proc" "$R/sys" "$R/dev" "$R/tmp"

# BusyBox 静态版：提供 sh 和全套基础命令（Alpine 下后缀为 .static）
cp /bin/busybox.static "$R/bin/busybox"
for cmd in $(busybox --list); do
    ln -sf busybox "$R/bin/$cmd"
done

# 我们自己的 1 号进程：开机挂载虚拟文件系统，然后交出 shell
cat > "$R/init" <<EOF
#!/bin/sh
mount -t proc     none /proc
mount -t sysfs    none /sys
mount -t devtmpfs none /dev
echo ""
echo "Welcome to NiuziOs M0 - kernel \$(uname -r)"
export PS1="[niuzios] # "
exec /bin/sh
EOF
chmod +x "$R/init"

# 打包 initramfs（newc 格式是内核 initrd 的标准格式）
(cd "$R" && find . | cpio -o -H newc 2>/dev/null | gzip -9) > /out/initramfs.cpio.gz

# 导出 Debian 预编译内核，M1 会替换成我们自己编译的版本
cp /boot/vmlinuz-* /out/vmlinuz
ls -lh /out
'

echo "==> [3/3] 完成，产物在 $ROOT/build/"

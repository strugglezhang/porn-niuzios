#!/usr/bin/env sh
# M1：从源码编译属于 NiuziOs 自己的 amd64 内核
# 产物：build/bzImage-niuzios（替换 M0 使用的 Alpine 预编译内核）
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/kernel-version"
IMAGE="niuzios-builder:m0"
VOLUME="niuzios-kernel-build"
OLD_VOLUME="myos-kernel-build"

echo "==> [1/4] 确保构建镜像存在"
docker image inspect "$IMAGE" >/dev/null 2>&1 || docker build -t "$IMAGE" "$ROOT/docker"

echo "==> [2/4] 创建持久构建卷 ${VOLUME}（源码与编译缓存放这里，增量编译）"
docker volume create "$VOLUME" >/dev/null

# 品牌迁移：把旧卷的源码与编译缓存搬到新卷，避免重新下载和全量编译
if docker volume inspect "$OLD_VOLUME" >/dev/null 2>&1 \
   && [ -z "$(docker run --rm -v "$VOLUME":/v alpine:3.20 ls -A /v 2>/dev/null)" ]; then
    echo "    迁移旧构建卷 ${OLD_VOLUME} -> ${VOLUME}"
    docker run --rm -v "$OLD_VOLUME":/from -v "$VOLUME":/to alpine:3.20 \
        sh -c 'cp -a /from/. /to/'
fi

echo "==> [3/4] 容器内下载并编译 Linux ${KERNEL_VERSION}（首次约 10~20 分钟）"
docker run --rm \
    -e KERNEL_VERSION="$KERNEL_VERSION" \
    -e KERNEL_MIRROR="$KERNEL_MIRROR" \
    -v "$ROOT/build:/out" \
    -v "$VOLUME:/kernel" \
    "$IMAGE" sh -eu -c '
set -x
cd /kernel
TARBALL="linux-$KERNEL_VERSION.tar.xz"

# 1. 下载源码（已存在则跳过）
if [ ! -d "linux-$KERNEL_VERSION" ]; then
    # 部分镜像源拒绝 busybox wget 的默认 UA，显式声明；失败则走阿里云兜底
    wget -q -U "niuzios-builder/1.0" "$KERNEL_MIRROR/$TARBALL" -O "$TARBALL" || \
    wget -q -U "niuzios-builder/1.0" "https://mirrors.aliyun.com/linux-kernel/v6.x/$TARBALL" -O "$TARBALL"
    tar xf "$TARBALL"
fi

cd "linux-$KERNEL_VERSION"

# 2. 生成默认配置，再做 NiuziOs 定制
make O=/kernel/build x86_64_defconfig

./scripts/config --file /kernel/build/.config \
    --set-str LOCALVERSION "-niuzios" \
    -d MODULES          `# 关闭可装载模块：需要的驱动全部内建，启动不依赖 initrd 模块` \
    -d DEBUG_INFO       `# 关闭调试信息：大幅加快编译、缩小体积` \
    -d DEBUG_INFO_BTF   `# 避免对 pahole 的依赖` \
    -e VIRTIO           `# 以下为 M2 磁盘/网络启动预埋，全部内建` \
    -e VIRTIO_PCI \
    -e VIRTIO_BLK \
    -e VIRTIO_NET \
    -e DRM_BOCHS \
    -e SYSFB_SIMPLEFB \
    -e DRM_FBDEV_EMULATION \
    -e FRAMEBUFFER_CONSOLE \
    -e FRAMEBUFFER_CONSOLE_DETECT_PRIMARY \
    -e FB \
    -e VMWARE_PVSCSI -e VMXNET3 -e HYPERV -e HYPERV_NET -e HYPERV_STORAGE \
    -e MEGARAID_SAS -e SCSI_MPT3SAS \
    -e USB_XHCI_HCD -e USB_EHCI_HCD -e USB_STORAGE -e HID_GENERIC \
    -e EFI_ZBOOT \
    -e CMDLINE_BOOL \
    --set-str CMDLINE "root=LABEL=NIUZIOS rw console=tty0 console=ttyS0,115200 quiet loglevel=3" \
    -e NF_TABLES \
    -e NF_TABLES_INET \
    -e NF_TABLES_NETDEV \
    -e SECURITY -e SECURITY_YAMA -e SECURITY_LOCKDOWN_LSM \
    -e HARDENED_USERCOPY -e SECURITYFS -e MODULE_SIG \
    -e NFT_CT \
    -e NFT_COUNTER \
    -e NFT_LOG \
    -e NFT_LIMIT \
    -e NFT_REJECT \
    -e NFT_MASQ \
    -e NFT_NAT \
    -e NFT_COMPAT \
    -e NF_CONNTRACK \
    -e EXT4_FS \
    -e SERIAL_8250_CONSOLE

make O=/kernel/build olddefconfig

# 3. 编译内核镜像（16 核并行）
make O=/kernel/build -j"$(nproc)" bzImage

# 4. 导出产物
cp /kernel/build/arch/x86/boot/bzImage /out/bzImage-niuzios

# 4a. live ISO 专用内核：内置 initrd 路径，作为未改动的 EFI PE 直接启动
./scripts/config --file /kernel/build/.config \
    --set-str CMDLINE "console=tty0 console=ttyS0,115200 quiet loglevel=3 initrd=/initramfs.cpio.gz"
make O=/kernel/build olddefconfig
make O=/kernel/build -j"$(nproc)" bzImage
cp /kernel/build/arch/x86/boot/bzImage /out/bzImage-live

# EFI zboot 产物：UEFI 固件可直接执行的自解压 PE
if [ -f /kernel/build/arch/x86/boot/vmlinuz.efi ]; then
    cp /kernel/build/arch/x86/boot/vmlinuz.efi /out/vmlinuz-efi
fi
ls -lh /out/bzImage-niuzios
ls -lh /out/bzImage-live
ls -lh /out/vmlinuz-efi 2>/dev/null || true
'

echo "==> [4/4] 完成：$ROOT/build/bzImage-niuzios"
echo "    用 scripts/run-m1.sh 启动自研内核"

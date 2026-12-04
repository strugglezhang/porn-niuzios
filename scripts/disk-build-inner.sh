#!/bin/sh
# 在特权构建容器内执行：组装 NiuziOs GPT/MBR 双引导磁盘镜像
set -eu

DISK_SIZE_MB="${DISK_SIZE_MB:-640}"

sh /scripts/make-rootfs.sh /tmp/rootfs
R=/tmp/rootfs

IMG=/tmp/niuzios-disk.img
rm -f "$IMG"
truncate -s "${DISK_SIZE_MB}M" "$IMG"

# MBR 也可承载 ESP，UEFI 规范支持；BIOS 走 extlinux，UEFI 走 EFI Stub
sfdisk "$IMG" <<EOF
label: dos
unit: sectors

start=2048, size=1046528, type=83, bootable
start=1048576, size=262144, type=ef
EOF

FULL=$(losetup -f --show "$IMG")
ROOTPART=$(losetup -f --show -o $((2048 * 512)) --sizelimit $((1046528 * 512)) "$IMG")
ESP=$(losetup -f --show -o $((1048576 * 512)) --sizelimit $((262144 * 512)) "$IMG")
trap "losetup -d $ROOTPART 2>/dev/null; losetup -d $ESP 2>/dev/null; losetup -d $FULL 2>/dev/null" EXIT

mkfs.vfat -F32 -n NIUZIOS-EFI "$ESP"
# 禁用 64bit/metadata_csum，保证 syslinux 6.04 能在 ext4 上读取内核
mkfs.ext4 -q -F -L NIUZIOS -O ^64bit,^metadata_csum,^metadata_csum_seed "$ROOTPART"

M=/tmp/mnt
mkdir -p "$M"
mount "$ROOTPART" "$M"
mkdir -p "$M/boot/efi"
mount "$ESP" "$M/boot/efi"
trap "umount $M/boot/efi 2>/dev/null; umount $M 2>/dev/null; losetup -d $ROOTPART 2>/dev/null; losetup -d $ESP 2>/dev/null; losetup -d $FULL 2>/dev/null" EXIT

cp -a "$R"/. "$M"/

# 磁盘引导专用 initramfs：findfs 按 LABEL 找根，适配 vda/sda/nvme
sh /scripts/build-disk-initramfs.sh /tmp/disk-initramfs.cpio.gz "$R"
cp /tmp/disk-initramfs.cpio.gz "$M/boot/initramfs"

# UEFI：Linux EFI Stub，固件直接执行内核，不依赖 GRUB/NVRAM
mkdir -p "$M/boot/efi/EFI/BOOT"
# bzImage 本身就是 EFI PE，配合内核内置 CMDLINE 直接放到标准可移动启动路径
cp "$M/boot/vmlinuz" "$M/boot/efi/EFI/BOOT/BOOTX64.EFI"

# BIOS：syslinux/extlinux
# extlinux 装在文件系统根目录，syslinux 经典布局，多分区兼容性最好
cp /usr/share/syslinux/ldlinux.c32 "$M/" 2>/dev/null || true
cp /usr/share/syslinux/libcom32.c32 "$M/" 2>/dev/null || true
cp /usr/share/syslinux/libutil.c32 "$M/" 2>/dev/null || true
cat > "$M/extlinux.conf" <<EOF
DEFAULT niuzios
PROMPT 0
TIMEOUT 10

LABEL niuzios
  MENU LABEL NiuziOs BIOS - 咱老百姓自己的系统
  KERNEL /boot/vmlinuz
  INITRD /boot/initramfs
  APPEND root=LABEL=NIUZIOS rw console=tty0 console=ttyS0,115200 quiet loglevel=3
EOF
extlinux -i "$M"
dd if=/usr/share/syslinux/mbr.bin of="$IMG" bs=440 count=1 conv=notrunc status=none

cat > "$M/etc/fstab" <<EOF
# /etc/fstab - NiuziOs 双引导
/dev/vda1  /          ext4  rw,relatime  0  1
/dev/vda2  /boot/efi  vfat  defaults     0  2
proc       /proc      proc  defaults     0  0
sysfs      /sys       sysfs defaults     0  0
EOF

sync
umount "$M/boot/efi"
umount "$M"
losetup -d "$ROOTPART"
losetup -d "$ESP"
losetup -d "$FULL"
trap - EXIT

cp "$IMG" /out/niuzios-disk.img
ls -lh /out/niuzios-disk.img

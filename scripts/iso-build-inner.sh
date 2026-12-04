#!/bin/sh
# 在构建容器内执行：制作 BIOS+UEFI 双引导 live ISO
# AUTOINSTALL=1 时产出自动安装 ISO（开机自动装到 /dev/vda 后关机）
set -eu

sh /scripts/make-rootfs.sh /tmp/liveroot

# live initramfs
cd /tmp/liveroot
find . | cpio -o -H newc 2>/dev/null | gzip -9 > /tmp/initramfs.cpio.gz

ISO=/tmp/isodir
rm -rf "$ISO"
mkdir -p "$ISO/isolinux" "$ISO/efi" "$ISO/boot"

# 输出文件名与额外内核参数
OUT_ISO=/out/niuzios-live.iso
EXTRA_APPEND=""
if [ "${AUTOINSTALL:-0}" = "1" ]; then
    OUT_ISO=/out/niuzios-autoinstall.iso
    EXTRA_APPEND=" niuzi-autoinstall"
fi

# 内核与 initramfs
cp /out/bzImage-niuzios "$ISO/boot/vmlinuz"
cp /tmp/initramfs.cpio.gz "$ISO/boot/initramfs.cpio.gz"

# BIOS 引导：isolinux
cp /usr/share/syslinux/isolinux.bin "$ISO/isolinux/"
cp /usr/share/syslinux/ldlinux.c32 "$ISO/isolinux/" 2>/dev/null || true
cp /usr/share/syslinux/libcom32.c32 "$ISO/isolinux/" 2>/dev/null || true
cp /usr/share/syslinux/libutil.c32 "$ISO/isolinux/" 2>/dev/null || true
cat > "$ISO/isolinux/isolinux.cfg" <<EOF
SERIAL 0 115200
CONSOLE 0
PROMPT 0
TIMEOUT 20
DEFAULT niuzios

LABEL niuzios
  MENU LABEL NiuziOs Live BIOS - 咱老百姓自己的系统
  KERNEL /boot/vmlinuz
  INITRD /boot/initramfs.cpio.gz
  APPEND console=tty0 console=ttyS0,115200 quiet loglevel=3${EXTRA_APPEND}
EOF

# UEFI 引导：bzImage 本身就是 EFI PE
EFI_IMG=/tmp/efiboot.img
rm -f "$EFI_IMG"
# 96MB：容纳 EFI 内核(13MB+)、live initramfs 与 FAT 元数据
mkfs.vfat -C -F32 -n NIUZIOS-EFI "$EFI_IMG" 196608 >/dev/null
mkdir -p /tmp/efistage/EFI/BOOT
cp /out/bzImage-live /tmp/efistage/EFI/BOOT/BOOTX64.EFI

# 自动安装模式：给 EFI 内核附加带 niuzi-autoinstall 的 cmdline 段
if [ "${AUTOINSTALL:-0}" = "1" ]; then
    printf 'console=tty0 console=ttyS0,115200 quiet loglevel=3 initrd=/initramfs.cpio.gz niuzi-autoinstall\n' > /tmp/efi-cmdline
    objcopy --add-section .cmdline=/tmp/efi-cmdline \
        --change-section-vma .cmdline=0x30000 \
        /tmp/efistage/EFI/BOOT/BOOTX64.EFI
fi
cp /tmp/initramfs.cpio.gz /tmp/efistage/initramfs.cpio.gz

mcopy -i "$EFI_IMG" -s /tmp/efistage/EFI ::EFI
mcopy -i "$EFI_IMG" /tmp/efistage/initramfs.cpio.gz ::initramfs.cpio.gz
cp "$EFI_IMG" "$ISO/efi/efiboot.img"

# 混合 ISO：BIOS El Torito + UEFI El Torito + GPT 兼容
xorriso -as mkisofs \
    -o "$OUT_ISO" \
    -isohybrid-mbr /usr/share/syslinux/mbr.bin \
    -c isolinux/boot.cat \
    -b isolinux/isolinux.bin \
    -no-emul-boot -boot-load-size 4 -boot-info-table \
    -eltorito-alt-boot \
    -e efi/efiboot.img \
    -no-emul-boot \
    -isohybrid-gpt-basdat \
    "$ISO" 2>&1 | tail -8

ls -lh "$OUT_ISO"

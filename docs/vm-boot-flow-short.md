# ISO 启动极简版

## 一句话说明

Apple 虚拟机固件按 UEFI 规范，从 ISO 的 EFI 分区里找到
`EFI/BOOT/BOOTX64.EFI` 并执行；这个文件就是带 EFI Stub 的 Linux 内核，
内核再加载同目录的 `initramfs.cpio.gz`，最后进入 NiuziOs live 系统。

## 启动链路

```text
NiuziVM / MiniVirtual
  → Apple Virtualization.framework
  → UEFI 固件
  → ISO 的 EFI/BOOT/BOOTX64.EFI
  → Linux 6.18.65-niuzios
  → initramfs.cpio.gz
  → /init → /sbin/init
  → NiuziOs 自研 init
  → 7 个系统服务
  → tty1 图形登录界面
```

## ISO 里关键文件

```text
/boot/vmlinuz
/boot/initramfs.cpio.gz
/efi/efiboot.img
/isolinux/isolinux.bin
```

`efiboot.img` 里面：

```text
/EFI/BOOT/BOOTX64.EFI
/initramfs.cpio.gz
```

## 为什么屏幕不黑了

内核参数同时输出到图形屏幕和串口：

```text
console=tty0 console=ttyS0,115200
```

并且启用了：

```text
FRAMEBUFFER_CONSOLE
DRM_FBDEV_EMULATION
SYSFB_SIMPLEFB
DRM_VIRTIO_GPU
DRM_BOCHS
```

所以虚拟机窗口能看到启动日志和登录提示。

## 当前虚拟机硬件

| 设备 | 配置 |
|---|---|
| CPU | 2 核 |
| 内存 | 1GB |
| 硬盘 | 20GB virtio 可写磁盘 |
| 光驱 | niuzios-live.iso，只读 |
| 网络 | NAT，自动 DHCP |
| 显卡 | virtio graphics，1280×800 |
| 固件 | UEFI |

## 登录

```text
root / niuzios
niuzi / niuzios
```

## 安装到硬盘

```sh
lsblk
niuzi-install /dev/vda
```

装完关机，卸载 ISO，再从硬盘启动。

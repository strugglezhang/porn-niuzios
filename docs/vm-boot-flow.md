# NiuziOs 虚拟机与 ISO 启动流程说明

## 1. 当前这套虚拟机是谁启动的

当前不是 MiniVirtual 启动的，而是一个临时的 macOS 原生 Swift 启动器：

```text
/tmp/NiuziVM/NiuziVM
```

它调用 macOS 自带的 Apple Virtualization.framework，直接创建并启动虚拟机。
MiniVirtual 底层同样使用 Apple Virtualization.framework，因此二者使用的是同一套官方虚拟化能力。

启动器源码：

```text
/tmp/NiuziVM/main.swift
```

## 2. 虚拟机挂载了什么

### 2.1 ISO 光盘

ISO 路径：

```text
<项目根目录>/build/niuzios-live.iso（构建后生成）
```

在 Swift 配置中，它被作为只读 USB 大容量存储设备挂载：

```swift
let cd = VZUSBMassStorageDeviceConfiguration(
    attachment: try VZDiskImageStorageDeviceAttachment(
        url: URL(fileURLWithPath: isoPath),
        readOnly: true
    )
)
```

客户机中通常会把它识别为光盘或可移动存储设备。

### 2.2 可写虚拟硬盘

硬盘路径：

```text
<项目根目录>/build/ 下的磁盘镜像（构建后生成）
```

大小：20GB

在 Swift 配置中，它被作为 virtio 块设备挂载：

```swift
let disk = VZVirtioBlockDeviceConfiguration(
    attachment: try VZDiskImageStorageDeviceAttachment(
        url: URL(fileURLWithPath: diskPath),
        readOnly: false
    )
)
```

当前这块盘主要用于后续执行 `niuzi-install` 安装系统。

### 2.3 UEFI NVRAM

NVRAM 路径：

```text
/tmp/NiuziVM/NVRAM
```

Apple Virtualization.framework 使用 `VZEFIBootLoader` 和 `VZEFIVariableStore`
提供 UEFI 固件环境。

## 3. 虚拟机硬件配置

| 硬件 | 配置 |
|---|---|
| CPU | 2 vCPU |
| 内存 | 1GB |
| 固件 | UEFI |
| 硬盘 | virtio block，20GB，可写 |
| 光驱 | USB mass storage，只读 ISO |
| 网卡 | virtio network，NAT |
| 显卡 | virtio graphics，1280×800 |
| 输入 | USB 键盘、USB 指针设备 |

## 4. ISO 内部结构

`niuzios-live.iso` 是混合 ISO，同时支持 BIOS 和 UEFI。

关键文件：

```text
/boot/vmlinuz
/boot/initramfs.cpio.gz
/efi/efiboot.img
/isolinux/isolinux.bin
/EFI/BOOT/BOOTX64.EFI   （位于 efiboot.img 内）
/initramfs.cpio.gz       （位于 efiboot.img 内）
```

其中：

- BIOS 启动走 isolinux/syslinux
- UEFI 启动走标准可移动启动路径 `\EFI\BOOT\BOOTX64.EFI`

## 5. UEFI 是怎么找到系统的

UEFI 固件启动时，会在可移动介质上自动查找：

```text
\EFI\BOOT\BOOTX64.EFI
```

NiuziOs 的 `BOOTX64.EFI` 不是 GRUB，而是 Linux 内核的 EFI Stub 形态。

它由 `bzImage-live` 直接放入标准路径，内置命令行参数：

```text
console=tty0 console=ttyS0,115200 initrd=/initramfs.cpio.gz
```

含义：

- `console=tty0`：输出到虚拟机图形屏幕
- `console=ttyS0,115200`：同时输出到串口，方便自动化测试
- `initrd=/initramfs.cpio.gz`：从同 ESP 中加载 initramfs

## 6. 内核之后发生了什么

启动顺序：

```text
UEFI 固件
  → 执行 EFI/BOOT/BOOTX64.EFI
  → Linux EFI Stub 内核启动
  → 加载 initramfs.cpio.gz
  → 内核把 initramfs 挂载为临时根文件系统
  → 执行 /init
  → /init 是 /sbin/init 的符号链接
  → 启动 NiuziOs 自研 C 版 init
  → init 按依赖顺序启动服务单元
```

当前服务单元：

```text
10-boot-demo.svc
15-syslog.svc
20-console-getty.svc
25-tty1-getty.svc
30-network.svc
35-firewall.svc
40-sshd.svc
45-ntp.svc
```

## 7. 为什么图形屏幕现在能看到内容

早期版本使用：

```text
console=ttyS0 quiet
```

所有日志都输出到串口，图形屏幕没有内容，所以虚拟机窗口看起来是黑屏。

现在改为：

```text
console=tty0 console=ttyS0,115200
```

同时内核启用了：

```text
CONFIG_DRM_FBDEV_EMULATION
CONFIG_FRAMEBUFFER_CONSOLE
CONFIG_SYSFB_SIMPLEFB
CONFIG_DRM_BOCHS
CONFIG_DRM_VIRTIO_GPU
```

因此：

- 串口能继续用于自动化测试
- 图形控制台 tty1 能显示启动日志和登录提示符
- `25-tty1-getty.svc` 负责在屏幕上提供登录终端

## 8. live 模式和安装模式的区别

### live 模式

当前直接从 ISO 启动就是 live 模式：

- 系统运行在内存和 initramfs 中
- 可以体验、联网、SSH、使用 apk
- 关机后未写入硬盘的改动会丢失

### 安装模式

进入 live 系统后，执行：

```sh
lsblk
niuzi-install /dev/vda
```

安装器会：

1. 创建 MBR 分区表
2. 创建可引导 ext4 根分区
3. 创建 FAT32 EFI 系统分区
4. 复制 live 根文件系统到硬盘
5. 安装 extlinux BIOS 引导
6. 放置 EFI Stub 标准启动文件
7. 写入 fstab 和引导配置

安装完成后，卸载 ISO，从虚拟硬盘启动即可进入持久系统。

## 9. 默认登录信息

```text
root / niuzios
niuzi / niuzios
```

首次部署后建议立即修改密码：

```sh
passwd root
passwd niuzi
```

## 10. 常用排查命令

在 NiuziOs 内执行：

```sh
uname -a
ip addr
ip route
ss -tlnp
nft list ruleset
ps
ls /dev/fb0 /dev/dri/
cat /sys/class/tty/tty0/active
```

如果图形屏幕黑屏但串口正常，重点检查：

```sh
ls /dev/fb0
ps | grep getty
cat /proc/cmdline
```

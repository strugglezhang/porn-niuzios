# NiuziOs 自动安装（虚拟机软件免交互装机）

## 解决什么问题

Apple Virtualization（MiniVirtual 同款）等虚拟机软件的串口无法直接喂命令，
手工在图形窗口里敲安装流程不方便。自动安装 ISO 启动后无需任何操作，
自动把系统装到第一块 virtio 磁盘并关机。

## 构建自动安装 ISO

```sh
./scripts/build-auto-iso.sh
```

产物：

```text
build/niuzios-autoinstall.iso
```

## 在虚拟机软件中安装

1. 新建虚拟机，操作系统选 Other Linux 64-bit
2. 光驱挂 niuzios-autoinstall.iso
3. 挂一块 ≥640MB 的虚拟硬盘（virtio/SATA 均可）
4. 固件 BIOS 或 UEFI 都支持
5. 开机，等待自动安装完成后虚拟机关机
6. 卸载 ISO，从虚拟硬盘启动即进入持久系统

## 实现原理

- auto ISO 的内核 cmdline 追加 `niuzi-autoinstall`
  - BIOS：isolinux APPEND 追加
  - UEFI：objcopy 给 EFI 内核附加 .cmdline 段
- 服务单元 50-autoinstall.svc（AFTER=boot-demo，不依赖网络）
- /usr/sbin/niuzi-autoinstall 检测 cmdline 标记：
  - 无标记：立即退出，普通 live ISO 不受影响
  - 有标记：等待 /dev/vda 或 /dev/sda，调用 niuzi-install，完成后 poweroff
- 全程日志写入 /var/log/autoinstall.log

## 实测结果（2026-11-30）

QEMU virtio 环境端到端验证：

- 2GB 空白磁盘 + auto ISO 启动
- 自动分区：vda1=ext4 根(511MB,可引导)，vda2=FAT32 ESP(128MB)
- 自动写入 extlinux BIOS 引导 + EFI Stub 标准启动文件
- 安装完成自动关机
- 摘除 ISO 后从硬盘启动成功，内核 6.18.65-niuzios，8 个服务单元就位

## 与普通 live ISO 的区别

| 文件 | 行为 |
|---|---|
| niuzios-live.iso | 进 live 系统，手动 niuzi-install |
| niuzios-autoinstall.iso | 开机自动安装到第一块盘后关机 |

两者内核、根文件系统、服务完全一致，仅 cmdline 标记不同。

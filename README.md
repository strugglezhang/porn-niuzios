# NiuziOS（牛子系统）

> 咱老百姓自己的轻量级服务器操作系统 —— 免费、自由、轻量，代码攥在自己手里。

NiuziOS 是一个基于 Linux 6.18 内核的轻量级服务器发行版，采用 musl libc + Alpine
软件生态，自研 1 号进程 init、服务管理、安装器与一整套 `niuzi` 运维命令。
纯命令行、无桌面，BIOS/UEFI 双引导，可在 QEMU、VirtualBox、VMware、Hyper-V
等虚拟化平台安装运行。

---

## 特性

- **自研内核**：Linux 6.18.65，关闭可加载模块，驱动全部内建，覆盖
  virtio / SATA / SCSI / Hyper-V / VMware 磁盘与网卡
- **自研 init（C 语言）**：服务单元依赖排序、崩溃自动重生、控制台输出隔离
- **双引导**：BIOS 走 extlinux，UEFI 走 Linux EFI Stub，不依赖 GRUB；
  initramfs 按文件系统 LABEL 找根，设备名在 vda/sda/nvme 间变化都能启动
- **两种安装镜像**：
  - `niuzios-autoinstall.iso`：开机自动分区安装
  - `niuzios-live.iso`：手动安装 / 救援模式
- **18 个自研运维命令**，统一由 `niuzi` 入口调度（巡检、审计、备份、升级、网络等）
- **安全基线达标**：nftables 默认 drop、root 仅密钥登录、YAMA/ASLR 等内核硬化，
  `niuzi audit` 实测 0 高危
- **轻量**：镜像约 292MB，开机内存占用约 35MB
- 内置 Python 3.12 / Perl / Lua 5.4，Ruby/Node 按需安装

---

## 目录结构

```
porn-niuzios/
├── docker/        构建环境镜像（Dockerfile）
├── scripts/       构建、打包、测试脚本
├── src/           自研源码（init、包管理器等）
├── rootfs/        根文件系统素材（服务单元、自研命令、配置）
├── iso/           ISO 产物目录
├── dist/          发布材料（ISO、校验和，不入库）
└── docs/          设计文档与能力清单
```

### 关键脚本

| 脚本 | 作用 |
|------|------|
| `scripts/build-kernel.sh` | 编译自研内核 |
| `scripts/make-rootfs.sh` | 组装根文件系统 |
| `scripts/build-disk.sh` | 构建可启动磁盘镜像 |
| `scripts/build-iso.sh` | 构建 live ISO |
| `scripts/build-auto-iso.sh` | 构建自动安装 ISO |
| `scripts/release-sign.sh` | 生成 sha256 校验和与 GPG 签名 |
| `scripts/test-*.sh` | 各阶段回归测试 |

---

## 快速开始

### 在虚拟机中安装（以 VirtualBox 为例）

1. 新建虚拟机，类型选 Linux 2.6/4.x/5.x (64-bit)，内存 ≥1GB，新建一块虚拟硬盘
2. 光驱挂载 `niuzios-autoinstall.iso`，磁盘控制器保持默认 SATA
3. 开机，系统自动分区并安装，完成后自动关机
4. 卸载 ISO，再次开机即进入 NiuziOS

### 登录

- 普通用户：`niuzi` / 密码 `niuzios`
- root 仅支持 SSH 密钥登录；本地终端用 `sudo` 提权
- 首次启动 firstboot 会引导修改默认密码

### 上手命令

```sh
niuzi help        # 查看全部命令
niuzi console     # 全屏交互式运维控制台
niuzi fetch       # 系统信息总览
niuzi doctor      # 健康巡检
niuzi audit       # 安全审计
niuzi ctl list    # 查看服务状态
```

---

## 从源码构建

依赖 Docker，所有编译在容器内完成，不污染宿主机：

```sh
# 1. 构建内核
./scripts/build-kernel.sh

# 2. 构建 live / 自动安装 ISO
./scripts/build-iso.sh
./scripts/build-auto-iso.sh

# 3. 运行回归测试
./scripts/test-m3m4.sh
./scripts/test-m7.sh
```

产物输出到 `build/` 目录（已被 .gitignore 排除）。

---

## 验证镜像完整性

下载 ISO 与 `SHA256SUMS` 放在同一目录：

```sh
sha256sum -c SHA256SUMS
```

全部显示 `OK` 即完整可信；`FAILED` 说明文件损坏或被篡改。

---

## 文档

- [能力清单](docs/CAPABILITIES.md)：系统当前完整能力与已知短板
- [路线图](docs/ROADMAP.md)：开发历程与版本规划
- [发布说明](docs/RELEASE.md)：ISO 分发与下载验证
- [自动安装](docs/autoinstall.md)：autoinstall 机制说明
- [虚拟机引导原理](docs/vm-boot-flow.md)：引导链路详解

---

## 已知限制

- 目前仅在虚拟机环境验证，物理真机兼容性待检验
- 内核与自研 init 暂不支持在线升级，需重装
- 尚未实现 Secure Boot 签名链
- 软件生态依赖 Alpine 仓库，自研源仅含示例包

---

## 许可证

待补充（建议为 GPL-2.0，与 Linux 内核一致）

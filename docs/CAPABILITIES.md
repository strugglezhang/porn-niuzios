# NiuziOS 能力清单（CAPABILITIES）

> 版本：NiuziOS 1.0 Server
> 内核：Linux 6.18.65-niuzi（自研编译）
> 更新：2026-12-03
> 定位：轻量级服务器操作系统，纯命令行、无桌面

本文档基于代码与实测结果整理，描述系统当前**真实具备**的能力，
以及诚实记录**尚不具备**的能力。

---

## 一、内核与底层

- 基于 Linux 主线 6.18.65 自行编译，关闭可加载模块（MODULES=n），驱动全部内建
- 磁盘控制器：virtio-blk、SATA/AHCI、IDE/PIIX、VMware PVSCSI、LSI MPT3SAS、MegaRAID
- 网卡：virtio-net、e1000、e1000e、vmxnet3、Hyper-V net、Realtek r8169
- 显卡/显示：virtio-gpu、bochs、Intel i915、帧缓冲控制台（FRAMEBUFFER_CONSOLE）
- 跨虚拟化平台：Hyper-V、VMware、USB（XHCI/EHCI/USB_STORAGE/HID）
- 内核安全硬化：YAMA ptrace 防护、LOCKDOWN LSM、HARDENED_USERCOPY、
  栈保护 STACKPROTECTOR_STRONG、地址空间随机化 ASLR、模块签名 MODULE_SIG

## 二、引导与安装

- BIOS + UEFI 双引导：BIOS 走 syslinux/extlinux，UEFI 走 Linux EFI Stub（不依赖 GRUB）
- 专用磁盘 initramfs，按文件系统 LABEL=NIUZIOS 定位根分区，
  设备名在 vda/sda/nvme 之间变化都能正常启动
- 自适应分区：根分区占满整盘，ESP 固定 128MB
- 两种 ISO：
  - `niuzios-live.iso`：进入 live 系统，手动 `niuzi install`，也可用于救机
  - `niuzios-autoinstall.iso`：开机检测硬盘后自动分区、安装、关机
- 已实测：QEMU virtio、VirtualBox/VMware 风格 SATA(SCSI) 均可安装并脱机启动

## 三、自研 1 号进程 init（C 语言）

- 读取 `/etc/niuzi/services/*.svc` 服务单元，按 AFTER 依赖做拓扑排序启动
- 常驻服务（RESPAWN=yes）崩溃自动重生
- 控制台归属隔离：只有标记 CONSOLE=yes 的服务能写终端，其余输出进日志，
  避免开机阶段冲掉登录提示
- 启动时兜底初始化 fd 0/1/2，修复部分平台 "bad file number"
- 彩色 `[ OK ]` 服务状态行与"系统就绪"横幅；非 TTY 自动降级纯文本

## 四、自研命令（18 个，`niuzi` 统一入口）

| 类别 | 命令 | 能力 |
|------|------|------|
| 总控 | `niuzi console` | 全屏交互式运维 TUI（纯 bash，零依赖） |
| 信息 | `niuzi fetch` | 彩色 ASCII logo + 硬件/系统信息面板 |
| 健康 | `niuzi doctor` | 九大项健康巡检，输出正常/警告/异常分级 |
| 安全 | `niuzi audit` | 安全基线审计，用 sshd -T 读实际生效值 |
| 安全 | `niuzi hardening` | 一键内核/SSH 安全加固 |
| 服务 | `niuzi ctl` | 服务 list/status/restart/stop |
| 网络 | `niuzi net` | show/dhcp/static，配置持久化 |
| 网络 | `niuzi port` | 端口连通性检测（替代 telnet） |
| 软件 | `niuzi app` | 按类别安装 web/db/lang/backup 等应用 |
| 软件 | `niuzi pkg` | 自研 GPG 签名软件包管理 |
| 运维 | `niuzi upgrade` | 系统升级（apk + 清缓存 + 升级后审计） |
| 运维 | `niuzi backup` | 配置备份/恢复，恢复前自动再备份 |
| 装机 | `niuzi install` | 交互式安装到磁盘 |
| 装机 | `niuzi autoinstall` | 自动安装（由 auto ISO 触发） |
| 装机 | `niuzi firstboot` | 首次启动强制修改默认密码 |
| 发布 | `niuzi verify` | ISO sha256 完整性与 GPG 签名验证 |
| 引导 | `niuzi-mkinitramfs` | 生成磁盘引导 initramfs |
| 调优 | `niuzi-tune` | 开机 sysctl/IO 调度器/swap 调优 |

## 五、网络与安全

- DHCP 自动获取；`niuzi net static` 可配静态地址并持久化
- nftables 防火墙，默认策略 drop，仅放行回环、已建立连接、ICMP、DHCP、NTP、SSH
- OpenSSH 9.7：root 仅密钥登录（prohibit-password）、MaxAuthTries 限制、
  禁空密码、关闭 X11/agent 转发、VERBOSE 审计
- 密码使用 SHA-512 哈希，无空密码账户
- sysctl 安全基线 20+ 项：kptr_restrict、dmesg_restrict、ptrace 限制、
  符号/硬链接防护、禁 ICMP 重定向、BPF 限制、SYN Cookie 等
- `niuzi audit` 实测结果：高危项 0
- 软件源 GPG 签名校验；ISO 提供 sha256 校验和，篡改可检出

## 六、系统服务（12 个服务单元）

firstboot（首次改密）、tune（性能调优）、boot-demo、syslog（系统日志）、
console-getty（串口）、tty1-getty（图形控制台）、network（网络）、
firewall（防火墙）、sshd（SSH）、autoinstall（自动安装）、ntp（时间同步）、
crond（定时任务）。

## 七、性能与工具链

- 开机自动调优：虚拟盘 IO 调度器切 none、TCP 缓冲区/连接队列/fastopen 优化、
  vm.swappiness=10、文件句柄上限 1048576
- swap 自适应：按内存大小计算（受磁盘 40% 约束，32MB~4GB），写入 fstab 持久化
- 常用工具齐全（200+ 包）：tmux、vim、nano、procps-ng、htop/iotop/iftop、
  tcpdump、strace、lsof、openssl、rsync、lvm2、mdadm、smartmontools、
  sqlite、zstd、curl、bash 等
- 脚本语言运行时：Python 3.12、Perl、Lua 5.4（命令 lua 软链），
  Ruby/Node.js 通过 `niuzi app lang` 按需安装（避免默认镜像臃肿）
- 时区默认 Asia/Shanghai（CST-8），localtime 与 /etc/TZ 均已配置
- 安静的 apk 包装器：过滤重复 fetch 噪声，安装只输出关键动作
- bash 彩色提示符，登录自动展示动态系统信息

## 八、质量保障

- 自动化回归测试：M3/M4（10 项）、M7（8 项）全部通过
- 镜像体积约 282MB，开机内存占用约 35MB
- 跨平台装机实测：virtio 识别 /dev/vda1，SATA 识别 /dev/sda1，均成功 switch_root

---

## 尚不具备的能力（诚实记录）

1. **未经过物理真机验证**：目前仅在虚拟机（QEMU/Apple VZ）测试，
   真实硬件的冷门网卡、NVMe、无线、主板 UEFI 兼容性未知
2. **核心组件无法在线升级**：`niuzi upgrade` 只覆盖 apk 包，
   内核、自研 init、引导链升级仍需重装，无版本迁移机制
3. **没有 CI 流水线**：构建依赖手动执行脚本，耗时长、易受镜像源抖动影响
4. **无 Secure Boot 签名链**：UEFI 可引导但未做安全启动认证
5. **无独立软件生态**：底层依赖 Alpine 仓库，自研源仅含示例包
6. **无 Web 管理界面**：按定位保持纯命令行，不提供图形/网页管理
7. **GPG 公钥分发机制未建立**：签名能力已具备，但用户获取可信公钥的渠道待完善

---

## 下一步硬骨头（优先级）

1. 真机 U 盘验证 / 硬件兼容性自检 ISO
2. 核心组件（内核/init/引导）在线升级与回滚
3. CI 自动构建与发布流水线
4. Secure Boot 签名启动
5. GPG 公钥可信分发

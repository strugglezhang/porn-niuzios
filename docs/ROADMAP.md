# NiuziOs（牛子系统）路线图（启动日期：2026-11-25）

目标：构建一个基于 Linux 内核的、咱老百姓自己的操作系统（发行版级），
最终可在 QEMU/物理机引导，拥有自己的 init、包管理、安装程序与桌面/服务形态。
Slogan：咱老百姓最好的系统——免费、自由、轻量，代码攥在自己手里。

> 系统当前完整能力见 [CAPABILITIES.md](CAPABILITIES.md)（含尚不具备的能力与下一步规划）

## 总体策略

不重复造内核（Linux Kernel 做底座），自己掌控的是：根文件系统、init 系统、
软件包选型与构建、镜像打包与引导链路。先用现成内核跑通全链路，再逐层替换为自研部件。

## 里程碑

### M0 — 最小可启动系统（第 1 周）
- [x] Docker 构建环境（Alpine 容器，USTC 镜像源，保证可复现）
- [x] 拿到内核 vmlinuz 6.6.142 + 静态 BusyBox，手工制作 initramfs（cpio newc + gzip）
- [x] 容器内 QEMU(TCG) 启动，看到自己的 shell 提示符（`/init` 由我们自己写）
- 验收：`run-m0.sh` 启动后出现 `[niuzios] #` 提示符 ✅ 2026-11-25 达成
- 备注：`job control turned off` 是 initramfs 无真实 tty 的正常现象，M2 引入 getty 后消失

### M1 — 自己编译内核（第 2~3 周）
- [x] 下载 Linux 6.18.65 LTS 源码（USTC/阿里云镜像，版本固定在 scripts/kernel-version）
- [x] x86_64_defconfig + NiuziOs 定制：LOCALVERSION=-niuzios、关闭 MODULES、virtio/ext4/串口全内建
- [x] 容器内 16 核并行编译 bzImage（13.3M，约 10 分钟，命名卷支持增量编译）
- [x] 替换预编译内核启动验证：`uname -r` 输出 `6.18.65-niuzios` ✅ 2026-11-26 达成
- 常用操作：
  - 重新编译：`scripts/build-kernel.sh`（改动后增量编译，很快）
  - 可视化裁剪内核：`docker run --rm -it -v niuzios-kernel-build:/kernel niuzios-builder:m0 sh -c 'cd /kernel/linux-*/ && make O=/kernel/build menuconfig'`

### M2 — 持久化根文件系统（第 4~5 周）
- [x] 512MB raw 磁盘镜像：DOS 分区表 + 可引导 ext4 分区（label=NIUZIOS）
- [x] 完整引导链：SeaBIOS → syslinux MBR → extlinux → /boot/vmlinuz（自研内核）
- [x] apk 组装动态根文件系统：musl libc + 动态链接 busybox（验证 ELF 解释器 /lib/ld-musl-x86_64.so.1）
- [x] 自研 /sbin/init（PID 1）：挂载虚拟文件系统、主机名、remount rw、getty 串口登录
- [x] 发行版身份：/etc/os-release（含 SLOGAN）、/etc/issue、/etc/motd 品牌横幅、/etc/fstab
- [x] 持久化验收（scripts/test-persistence.sh）：写文件→关机→重启读回，三项全 PASS ✅ 2026-11-26
- 产物：`build/niuzios-disk.img`，启动：`scripts/run-m2.sh`（纯硬盘启动，无 -kernel/-initrd）
- 已知简化：免登录 root shell（正式版接 /bin/login 密码认证）

### M3 — 自研 init 与服务管理（第 6~8 周）
- [x] C 编写静态 PID 1 init（src/init/init.c，musl 静态编译，替代 shell 版）
- [x] 服务单元 /etc/niuzi/services/*.svc：NAME/AFTER/EXEC/STOP/RESPAWN 字段
- [x] AFTER 依赖拓扑排序启动；一次性服务 waitpid，常驻服务后台托管
- [x] SIGCHLD 僵尸回收 + 常驻服务崩溃自动重生（实测 kill -9 后 pid 60→61 自动拉起）
- [x] SIGUSR2 优雅关机：逆序停服务 → sync → RB_POWER_OFF（niuzi-poweroff 触发）
- [x] 开机日志统一 [niuzi-init] 前缀，实测验收 scripts/test-m3m4.sh ✅ 2026-11-26

### M4 — 软件包体系（第 9~12 周）
- [x] 自研包管理器 niuzi-pkg（src/pkg/niuzi-pkg，ash 实现）
- [x] .npkg 格式：control 元数据 + data.tgz 负载；本地源 /var/niuzi/repo + INDEX
- [x] 已装数据库 /var/lib/niuzi-pkg/installed：文件清单支撑干净卸载
- [x] 子命令：list/info/install/remove/upgrade/index/build
- [x] 示例源：niuzi-hello（静态 C 程序）、niuzi-fortune（shell），构建期自动打包入盘
- [x] 全生命周期实测：安装→运行→重启仍在→卸载文件删除，10 项验收全 PASS ✅ 2026-11-26
- 下一步：接入真实软件（openssh/网络工具）、远程源与签名校验

### M5 — 网络与系统服务（第 13~16 周）
- [x] 内核内建 VIRTIO_NET，QEMU slirp 用户态网络（-netdev user + virtio-net-pci）
- [x] network 服务单元：network-up 拉起网卡 → busybox udhcpc 申请 DHCP
- [x] 自研 DHCP 回调脚本 /usr/share/udhcpc/default.script：IP/网关/resolv.conf 全套下发
- [x] 实测：eth0 拿到 10.0.2.15、DNS 10.0.2.3、wget http://example.com 成功 ✅ 2026-11-26
- 待办：openssh 远程登录、NTP 对时、持久化网络配置（M7+）

### M6 — 安装程序与可发布 ISO（第 17~20 周）
- [x] make-rootfs.sh 统一根文件系统组装（磁盘版/live 版同源）
- [x] live ISO（37MB）：isolinux + isohybrid MBR，dd 到 U 盘同样可引导
- [x] initramfs live 根（/init -> /sbin/init 符号链接，内核约定）
- [x] 自研安装器 niuzi-install：分区 → ext4 → 拷贝系统 → fstab/extlinux → MBR
- [x] 端到端实测：ISO 启动 → 装入 256MB 空白磁盘 → 脱介质从新盘启动，内核/软件源/网络/身份全部正常 ✅ 2026-11-26
- 产物：build/niuzios-live.iso、build/niuzios-disk.img、build/target-disk.img（安装器实测产物）

### M7 — 远程软件源与 SSH 服务器（纯服务器路线）✅ 2026-11-26
- [x] niuzi-pkg 升级：支持 /etc/niuzi-pkg/repos 配置 HTTP(S) 远程源，本地源与远程源并存
- [x] INDEX 携带 SHA256，远程下载后强制校验，失败即拒绝安装
- [x] 远程源构建脚本 build-remote-repo.sh（示例包 niuzi-neofetch）
- [x] openssh 9.7 集成，40-sshd.svc 服务单元（AFTER=network，崩溃重生）
- [x] 密码登录与密钥登录双开：默认 root 密码 niuzios（/etc/niuzi/credentials），密钥随构建导出
- [x] 实测 8 项全过：远程 list/install/校验/运行、guest 回环密码 SSH、hostfwd 端口转发 SSH
- [x] M2~M6 全量回归通过

### M8 — UEFI 双引导、安全与系统服务 ✅ 2026-11-30
- [x] UEFI 引导：bzImage 内置 CMDLINE 作为标准 EFI 可移动启动文件 BOOTX64.EFI，OVMF 实测通过
- [x] 双内核产物：bzImage-niuzios（内置 root=）+ bzImage-live（内置 initrd=），磁盘与 ISO 各用其宜
- [x] 双引导分区布局：MBR 下 vda1=可引导 ext4 根分区，vda2=FAT32 ESP；BIOS 走 extlinux，UEFI 走 EFI Stub
- [x] nftables 防火墙开机自加载：input 默认 drop，放行 lo/established/ICMP/DHCP/NTP/SSH
- [x] chrony NTP 对时服务（45-ntp.svc，AFTER=firewall，常驻重生）
- [x] syslogd 持久化系统日志到 /var/log/messages（15-syslog.svc）
- [x] 普通用户 niuzi（wheel 组可 sudo），root/niuzi 默认密码 niuzios
- [x] 软件源 GPG 信任链：构建期生成签名密钥，本地/远程 INDEX 强制 GPG 验签
- [x] 双 apk 镜像源（USTC + 阿里云），单源抖动不阻断构建
- [x] 安装器 niuzi-install 全面适配双引导布局，含 640MB 最小容量检查
- [x] 关键坑固化：ext4 禁用 64bit/metadata_csum 以兼容 syslinux；extlinux 改根目录经典布局
- 全量回归 27 项 PASS：UEFI(6) + 持久化(3) + M3/M4(10) + M7(8)

### M9+ — 工程化与真机（下一步候选）
- [ ] 真机安装验证（dd ISO 到 U 盘，物理机 BIOS/UEFI 引导）
- [ ] CI 定时构建：内核 → 根文件系统 → ISO 滚动发布
- [ ] 文档站与发布流程、版本号规范、arm64 多架构
- [ ] NTP 同步结果纳入自动化验收（当前仅验证服务运行与选源）

#### 2026-11-30：图形控制台修复（虚拟机黑屏问题）
- 现象：虚拟机图形窗口全黑，因内核参数 console=ttyS0 quiet 把全部输出导向串口
- 内核：启用 SYSFB_SIMPLEFB、DRM_FBDEV_EMULATION、FRAMEBUFFER_CONSOLE，生成 /dev/fb0
- 引导参数：console=tty0 console=ttyS0,115200 双输出，去掉 quiet，屏幕与串口同时可见
- 新增 25-tty1-getty.svc：图形控制台 tty1 登录终端，与串口 getty 并存、崩溃重生
- isolinux/extlinux/EFI Stub 三处引导配置统一改为双控制台
- 验证：/dev/fb0 + /dev/dri/card0 就位，screendump 实测 17 万+非黑像素，屏幕有文字输出
- M3/M4(10) + UEFI(6) 回归全通过

#### 2026-11-30：默认 shell 升级 bash + 服务器工具链补齐
- 光标/提示符问题根因：默认 shell 是 busybox ash（/bin/sh 软链），与是否安装 bash 无关
- root/niuzi 登录 shell 改为 /bin/bash，带彩色 PS1、ll/grep 别名、EDITOR=vim、UTF-8
- 双终端策略：tty1 图形终端走标准 login（账号密码登录进 bash）；
  ttyS0 串口 getty 免登录直连 bash，保留自动化测试与救机能力
- 新增默认工具：e2fsprogs-extra、parted、lvm2、mdadm、smartmontools、logrotate、tcpdump、strace、dcron
- 新增服务：55-crond.svc 定时任务（服务单元增至 10 个）、logrotate 日志轮转策略
- 开发工具（gcc/gdb/make/python3）不进默认镜像，按需 apk add，保持体积
- M3/M4(10) + M7(8) 回归全通过

#### 2026-11-30：服务器化终端体验优化
- 进程工具从 busybox 精简版升级 procps-ng 4.0.4：完整 ps aux/ps -ef 列、top/free/watch/pgrep/pkill
- 新增 tmux 3.4（多终端会话，断网不丢任务）、coreutils 完整 GNU 工具
- bash 环境静态化：/etc/bash/bashrc + profile.d/niuzi-bash.sh 全局生效
  - 服务器风格彩色 PS1（root 红、普通用户绿、路径蓝）
  - history 带时间戳、10000 条、多终端安全追加
  - 别名：ports=ss -tlnp、myip、ll、df -h、free -h 等
- motd 改为专业服务器登录横幅（ASCII logo + 常用命令速查），去掉口号式文案
- root/niuzi 默认 shell 直接建为 /bin/bash，不再事后 sed
- M3/M4(10) + M7(8) 回归全通过，live/auto ISO 同步重建（264MB）

#### 2026-12-01：交互噪声治理 + 登录体验 + 服务器工具补齐
- apk 包装器（/usr/local/bin/apk）：默认 --no-progress，安装类只输出 Installing/OK，
  过滤 4 源重复 fetch 噪声，失败回显完整日志，查询命令原样透传
- 修复 apk UNTRUSTED signature：显式安装 alpine-keys，构建末尾清空损坏的 apk 缓存索引
- 登录免回车：tty1-getty 包装器先清屏再 getty，服务排序移到 crond 之后（倒数第二启动），
  login 提示固定显示，不被后续服务日志顶掉
- chrony 调试输出重定向到 /var/log/chrony.log，NTP 选源信息不再刷屏
- 动态 motd（30-motd.sh）：figlet 风格 NIUZIOS 大字 logo + 实时主机/IP/内存/磁盘/负载/服务数
- 新增 openssl、rsync、xz、nano、man/mandoc 手册
- M3/M4(10) + M7(8) 回归全通过，live/auto ISO 重建（268MB）

#### 2026-12-01：跨虚拟机平台兼容性增强
- 实测模拟 VMware 默认硬件（ICH9 SATA 盘 /dev/sda + e1000 网卡）：
  live 启动→niuzi-install 装到 SATA 盘→摘除 ISO 脱机启动，全链路通过
- 内核新内建驱动（全部 =y）：
  - VMware 半虚拟化：VMWARE_PVSCSI、VMXNET3
  - Hyper-V：HYPERV、HYPERV_NET、HYPERV_STORAGE
  - 企业 RAID：MEGARAID_SAS、SCSI_MPT3SAS
  - 通用外设：USB_XHCI/EHCI、USB_STORAGE、HID_GENERIC
- 既有驱动已覆盖：ATA_PIIX、SATA_AHCI（SATA/IDE）、E1000/E1000E/R8169（网卡）、virtio 全套
- 安装器同时识别 /dev/vda（virtio）与 /dev/sda（SATA/SCSI），自动回退
- 新 live/auto ISO 269MB，M3/M4(10)+M7(8) 回归全通过

#### 2026-12-01：运维工具链与安全加固体系
- 新增 niuzi-doctor 一键巡检：系统/CPU内存/磁盘/网络/端口/服务/防火墙/安全/NTP 九大项，
  彩色分级（正常/警告/异常），干净系统 RC=0
- 服务单元新增 PROCNAME 字段，解决包装器进程名检测误报
- 新增 niuzi-hardening 安全加固：禁 root 密码登录、关密码认证、内核网络加固 sysctl
- 补齐命令：shutdown 兼容包装、ldd/ldconfig/getent（musl-utils）、socat
- 新增包：bind-tools、lsof；SSH 默认策略改为提示项而非故障
- M3/M4(10) + M7(8) 回归全通过，live/auto ISO 同步重建

#### 2026-12-01：NiuziOS 1.0 发行版基础设施
- 版本正式定版 1.0 Server（os-release 增加 VERSION_ID/BUILD_ID）
- niuzi-ctl 服务管理命令：list/status/restart/stop/enable，适配自研 init 的 .svc 单元
- niuzi-firstboot 首次启动强制改密：tty1 交互、三次重试、标记文件防重复，
  串口/SSH 不阻塞，堵住默认密码 niuzios 的安全口子
- niuzi-app 应用快速安装：web/db/lang/backup/net/monitor 分类封装 apk 包名
- 默认系统补入 zstd、zip、sqlite（高频基础工具，体积小）
- 应用层软件（nginx/数据库/语言运行时/容器）不预装，走 niuzi-app 按需安装保持精简
- M3/M4(10) + M7(8) 回归全通过

#### 2026-12-02：发行版特色"花活"——专属 CLI 与彩色开机
- niuzi-fetch：仿 neofetch 的专属系统信息工具，红色 ASCII logo 与硬件信息并排，
  纯 bash 零依赖，登录自动展示（可建 ~/.hidemotd 关闭）
- niuzi 统一命令入口：fetch/doctor/ctl/hardening/app/pkg/install 等子命令收编，
  用户只需记住 niuzi 一个命令
- init.c 彩色开机动画：isatty 自适应着色，绿色 [ OK ] 服务状态行，
  青色"NiuziOS 1.0 系统就绪"完成横幅，非 TTY 自动降级纯文本
- M3/M4(10) + M7(8) 回归全通过，测试断言适配新彩色格式

#### 2026-12-02：修复 VirtualBox 兼容性（bad file number + 根设备识别）
- 问题 1：init 启动时 fd 0/1/2 可能未就绪，输出报 EBADF(bad file number)
  - main 开头兜底打开 /dev/console，spawn_exec 日志失败回退 /dev/null
- 问题 2：extlinux 写死 root=/dev/vda1，VirtualBox 的 SATA 盘是 /dev/sda 导致 panic
  - 引导参数改为 root=LABEL=NIUZIOS，与具体设备名解耦
- 新增磁盘引导 initramfs（niuzi-mkinitramfs / build-disk-initramfs.sh）：
  busybox + musl 加载器 + findfs 按 LABEL 找根，自动适配 vda/sda/nvme
  - 关键：Alpine busybox 动态链接 musl，initramfs 必须带 ld-musl 库
  - 修复 ash 大括号展开不可靠，改显式 mkdir
- initramfs 实测：SATA 识别 /dev/sda1、virtio 识别 /dev/vda1，均成功 switch_root
- M3/M4(10) + M7(8) 回归全通过

#### 2026-12-02：性能调优与卡顿治理
- 新增 08-tune.svc + niuzi-tune 开机调优服务
- sysctl 调优（99-niuzi-perf.conf）：TCP 缓冲区/连接队列/fastopen、
  vm.swappiness=10、文件句柄 1048576、dirty 写回策略
- 虚拟磁盘 IO 调度器自动切 none（virtio/SATA/NVMe），减少无谓排队
- swap 自适应：按根分区可用空间 1/4 动态创建（32MB~2GB），写入 fstab 持久化，
  解决无 swap 时内存吃紧直接 OOM 卡死
- 新增实时诊断工具：iotop、iftop、hdparm
- M3/M4(10) + M7(8) 回归全通过

#### 2026-12-03：安全加固——从"光屁股"到基线达标
- 内核硬化（编译期 =y）：SECURITY_YAMA(ptrace 限制)、SECURITY_LOCKDOWN_LSM、
  HARDENED_USERCOPY、MODULE_SIG、STACKPROTECTOR_STRONG
- sysctl 安全基线（98-niuzi-security.conf）：kptr_restrict=2、dmesg_restrict=1、
  protected_symlinks/hardlinks/fifos、禁 ICMP 重定向、BPF 限制等 20+ 项
- SSH 加固（sshd_config.d 片段）：root 仅密钥登录(prohibit-password)、
  MaxAuthTries=4、关 X11/agent 转发、登录超时、VERBOSE 审计日志
- 新增 niuzi-audit 安全审计命令（niuzi audit）：7 大类检查，
  用 sshd -T 读实际生效值避免误判，输出高危/警告分级
- 审计实测：高危项从 1 降为 0，仅剩默认密码/密码认证两条合理警告
- M7 测试适配：SSH 验证改用 niuzi 普通用户（root 密码登录已禁用）
- M3/M4(10) + M7(8) 回归全通过

#### 2026-12-03：运维闭环补齐——升级/备份/网络管理
- niuzi-upgrade：一键安全升级（刷新索引→升级包→清缓存→升级后自动审计），
  支持 --check 仅检查；日志落 /var/log/niuzi-upgrade.log
- niuzi-backup：系统配置备份/恢复（/etc、/root、cron），
  -o 指定文件、-r 恢复（恢复前自动再备份防误操作，需输入 YES 确认）
- niuzi-net：网络配置工具，show 查看、dhcp 切自动、static 配静态 IP，
  持久化到 /etc/network.d/
- 三个命令全部收编入 niuzi 统一 CLI（upgrade/backup/net 子命令）
- M3/M4(10) + M7(8) 回归全通过，实测备份生成 247K、网络查看正常

#### 2026-12-03：交互式运维控制台（TUI）——发行版差异化特性
- niuzi-console（niuzi console）：纯 bash + ANSI 转义实现的全屏 TUI，零外部依赖
  - 系统概览面板：主机/内核/IP/内存/Swap/磁盘/负载/进程/端口实时数据
  - 服务状态面板：12 个服务彩色运行指示点（绿=运行/红=停止/黄=一次性）
  - 操作菜单：1-8 数字键直连 doctor/audit/ctl/net/pkg/backup/hardening/tune
  - r 刷新、q 退出，trap 保证退出时恢复光标和清屏
- niuzi-port：端口连通性检测（替代 telnet 的运维封装），通/不通带颜色和退出码
- 实测 TUI 完整渲染、q 正常退出 RC=0、端口检测准确
- M3/M4(10) + M7(8) 回归全通过

#### 2026-12-03：发布完整性保障（不是花活，是发行版底线）
- release-sign.sh：发布脚本，自动生成 ISO 的 sha256 校验和并 GPG 签名
- niuzi-verify：用户侧验证工具，校验完整性 + 可选验签，纳入 niuzi 统一 CLI
- 实测：正常镜像校验 OK；向 ISO 追加 1 字节后校验 FAILED、退出码 1，篡改可检出
- 每个 ISO 配套 .sha256 文件，发布流程：构建 → release-sign → 分发

#### 2026-11-26：服务器标配工具集入盘（0.3 增量）
- 背景：BusyBox 304 个 applet 覆盖基础命令（ls/cp/grep/find/awk 等一直都在），
  但 ss/dig/vim/htop/jq/tree/sudo 等专业工具缺失，手动 apk add 不持久化到镜像
- 方案：make-rootfs.sh 默认清单加入 iproute2 bind-tools vim htop jq tree sudo less curl bash tzdata
- 附带配置：时区 Asia/Shanghai（/etc/localtime + TZ=CST-8）、sudoers.d/wheel 策略
- 体积：根文件系统 33MB → 94MB，live ISO 39MB → 55MB，仍保持轻量
- 实测：10 个新命令全部可用，ss 可见 sshd 监听，M3~M7 全部回归通过

#### 2026-11-26：硬件驱动与防火墙补齐（0.3 增量）
- 内核：CONFIG_DRM_BOCHS 内建（QEMU std VGA），配合既有 DRM/VIRTIO_GPU/I915，
  实测 lspci 识别 VGA/网卡/块设备，/dev/dri/card0 绑定 bochs-drm
- 内核：nf_tables 全套从模块改为内建（NF_TABLES/NFT_CT/NFT_COUNTER/NFT_REJECT 等），
  解决关闭 MODULES 后 nft 报 cache initialization failed 的问题
- 系统：新增 nftables/pciutils/usbutils，35-firewall.svc 开机自动加载默认策略
- 默认策略：input policy drop，放行 lo/established/ICMP/DHCP/SSH(22)，output 全放行，forward drop
- 端到端实测：外部连 22 拿到 OpenSSH banner（放行），连 8080 超时（拦截）
- 服务单元增至 5 个：boot-demo / console-getty / network / firewall / sshd
- 全量回归通过：M2 持久化、M3/M4、M5/M6、M7 共 29 项 PASS

### 决策记录

#### 2026-11-26：本版本坚持 Alpine/musl 路线，yum/RPM 推迟到下一版本
- 现状：39MB live ISO + 512MB 磁盘镜像，musl 静态自研 init，apk 生态 24000+ 包覆盖全部服务器场景
- apk 已实测联网安装软件（curl 等）且重启持久化，当前没有换底座的实际痛点
- 切换 yum/RPM 的代价：glibc 替代 musl，镜像体积预计 39MB → 200MB+，基础镜像换 Rocky/AlmaLinux

#### 未来版本切换 yum 的预案（调研结论，执行时照此推进）
- 构建容器：Alpine → Rocky Linux 9 minimal（USTC 镜像：docker.mirrors.ustc.edu.cn/library/rockylinux:9-minimal）
- 根文件系统组装：`apk add --root` → `dnf --installroot=<R> install ... --releasever=9`
- 包格式：自研 .npkg 退役，示例包改写为 RPM spec + rpmbuild，createrepo 生成标准 repodata
- 包管理器：dnf（保留 yum 命令兼容层），软件源结构与 RHEL 系一致
- 不受影响、原样保留的自研部件：
  - 自研内核 6.18.65-niuzios（与 C 库无关）
  - C 版 init 与 .svc 服务单元框架（静态 musl 编译需改为静态 glibc 或动态链接）
  - niuzi-install 安装器、extlinux 引导链、live ISO 制作流程
- 兼容层过渡方案：切换前可先装 gcompat/libc6-compat 验证 glibc 二进制需求

## 目录约定

- `docker/`  构建环境镜像
- `scripts/` 各阶段构建/启动脚本
- `build/`   编译产物（内核、initramfs 等，不入库）
- `rootfs/`  根文件系统素材与自定义文件
- `iso/`     最终镜像产物
- `src/`     自研代码（init、包管理器等）
- `docs/`    设计文档与学习笔记

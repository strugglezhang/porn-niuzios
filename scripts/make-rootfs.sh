#!/bin/sh
# 容器内执行：组装 NiuziOs 根文件系统到指定目录
# 用法：make-rootfs.sh <目标根目录>
# 依赖挂载：/out(内核与产物) /overlay(rootfs) /src(自研代码) /scripts
set -eu

R="$1"
rm -rf "$R"

# ---------- 1. apk 基础系统 ----------
mkdir -p "$R/etc/apk"
cp /etc/apk/repositories "$R/etc/apk/repositories"
cp -a /etc/apk/keys "$R/etc/apk/keys"

# util-linux/e2fsprogs/syslinux 让装好的系统也自带分区与装机能力
# 末尾一组为服务器标配工具集：补齐 BusyBox 不提供的专业命令
# 镜像站偶发抖动时自动重试，避免整条构建链路中断
apk add --root "$R" --initdb --no-cache \
    alpine-baselayout musl busybox busybox-suid \
    alpine-keys ca-certificates \
    util-linux e2fsprogs syslinux \
    openssh openssh-client-default sshpass \
    iproute2 bind-tools vim htop jq tree sudo less curl bash tzdata \
    nftables pciutils usbutils \
    chrony gnupg \
    binutils dosfstools mtools \
    e2fsprogs-extra parted lvm2 mdadm smartmontools \
    logrotate tcpdump strace dcron ca-certificates \
    procps-ng tmux coreutils \
    openssl rsync xz nano man-pages mandoc \
    musl-utils lsof bind-tools socat \
    zstd zip sqlite iotop iftop hdparm \
    perl lua5.4 lua5.4-libs \
  || apk add --root "$R" --initdb --no-cache \
    alpine-baselayout musl busybox busybox-suid \
    alpine-keys ca-certificates \
    util-linux e2fsprogs syslinux \
    openssh openssh-client-default sshpass \
    iproute2 bind-tools vim htop jq tree sudo less curl bash tzdata \
    nftables pciutils usbutils \
    chrony gnupg \
    binutils dosfstools mtools \
    e2fsprogs-extra parted lvm2 mdadm smartmontools \
    logrotate tcpdump strace dcron ca-certificates \
    procps-ng tmux coreutils \
    openssl rsync xz nano man-pages mandoc \
    musl-utils lsof bind-tools socat \
    zstd zip sqlite iotop iftop hdparm \
    perl lua5.4 lua5.4-libs

mkdir -p "$R/boot/extlinux" "$R/root" "$R/home" "$R/mnt" "$R/opt" \
         "$R/proc" "$R/sys" "$R/dev" "$R/tmp" "$R/run"

# ---------- 2. NiuziOs 自有文件 ----------
cp -a /overlay/. "$R/"
chmod +x "$R/sbin/niuzi-poweroff" \
         "$R/etc/niuzi/boot-demo.sh" \
         "$R/usr/sbin/niuzi-install" \
         "$R/usr/sbin/network-up" \
         "$R/usr/sbin/sshd-up" \
         "$R/usr/sbin/tty1-getty" \
         "$R/usr/local/bin/apk" \
         "$R/usr/sbin/niuzi-autoinstall" \
         "$R/usr/sbin/shutdown" \
         "$R/usr/sbin/niuzi-doctor" \
         "$R/usr/sbin/niuzi-hardening" \
         "$R/usr/sbin/niuzi-app" \
         "$R/usr/sbin/niuzi-ctl" \
         "$R/usr/sbin/niuzi-firstboot" \
         "$R/usr/bin/niuzi" \
         "$R/usr/bin/niuzi-fetch" \
         "$R/usr/bin/niuzi-console" \
         "$R/usr/bin/niuzi-port" \
         "$R/usr/bin/niuzi-verify" \
         "$R/usr/sbin/niuzi-mkinitramfs" \
         "$R/usr/sbin/niuzi-tune" \
         "$R/usr/sbin/niuzi-audit" \
         "$R/usr/sbin/niuzi-upgrade" \
         "$R/usr/sbin/niuzi-backup" \
         "$R/usr/sbin/niuzi-net" \
         "$R/usr/sbin/chronyd-foreground" \
         "$R/usr/share/udhcpc/default.script"

# 磁盘引导 initramfs 的找根脚本，供 niuzi-mkinitramfs 打包
mkdir -p "$R/initramfs-disk"
cp /overlay/initramfs-disk/init "$R/initramfs-disk/init"
chmod +x "$R/initramfs-disk/init"

# EFI Stub 打包助手随系统分发，供 niuzi-install 在 live 环境中生成 BOOTX64.EFI
cp /scripts/make-efi-stub.sh "$R/usr/sbin/make-efi-stub"
chmod +x "$R/usr/sbin/make-efi-stub"

# ---------- 3. M3：编译 C 版 init ----------
gcc -O2 -static -o "$R/sbin/init" /src/init/init.c
# initramfs 约定：内核在内存根里只找 /init，做个符号链接兼容 live 启动
ln -sf sbin/init "$R/init"

# ---------- 4. M4：包管理器与本地软件源 ----------
mkdir -p "$R/usr/sbin" "$R/var/niuzi/repo" "$R/var/lib/niuzi-pkg/installed"
cp /src/pkg/niuzi-pkg "$R/usr/sbin/niuzi-pkg"
chmod +x "$R/usr/sbin/niuzi-pkg"
sh /scripts/build-packages.sh /src/pkg "$R/var/niuzi/repo" "$R/usr/sbin/niuzi-pkg"

# ---------- 4a. 时区与 sudo 基础策略 ----------
cp "$R/usr/share/zoneinfo/Asia/Shanghai" "$R/etc/localtime"
echo "Asia/Shanghai" > "$R/etc/timezone"
echo "CST-8" > "$R/etc/TZ"
# lua5.4 默认命令名带版本号，补一个通用 lua 软链
[ -e "$R/usr/bin/lua5.4" ] && ln -sf lua5.4 "$R/usr/bin/lua"
mkdir -p "$R/etc/sudoers.d"
cp /overlay/etc/sudoers.d/wheel "$R/etc/sudoers.d/wheel"
chmod 440 "$R/etc/sudoers.d/wheel"

# ---------- 4b. M7：root 密码 + 登录密钥（私钥导出到 build/ 供自动化验收） ----------
mkdir -p "$R/root/.ssh" /etc/niuzi-pkg
chmod 700 "$R/root/.ssh"
# 默认 root 密码 niuzios（与 /etc/niuzi/credentials 一致），chroot 写入 shadow
echo "root:niuzios" | chroot "$R" chpasswd

# 普通用户 niuzi：wheel 组可 sudo，默认密码 niuzios
chroot "$R" addgroup -S wheel 2>/dev/null || true
chroot "$R" adduser -D -G wheel -s /bin/bash niuzi
echo "niuzi:niuzios" | chroot "$R" chpasswd

# 默认登录 shell 切到 bash（/bin/sh 是 busybox ash，提示符和编辑能力弱）
sed -i 's#^root:\(.*\):/bin/sh#root:\1:/bin/bash#' "$R/etc/passwd"
sed -i 's#^niuzi:\(.*\):/bin/sh#niuzi:\1:/bin/bash#' "$R/etc/passwd"

# bash 环境由 rootfs 静态文件提供（/etc/bash/bashrc、profile.d、各用户 .bashrc）
chown 1000:10 "$R/home/niuzi/.bashrc"
if [ ! -f /out/niuzi-test-key ]; then
    ssh-keygen -t ed25519 -N "" -C "niuzios-test" -f /out/niuzi-test-key -q
fi
cp /out/niuzi-test-key.pub "$R/root/.ssh/authorized_keys"
chmod 600 "$R/root/.ssh/authorized_keys"

# ---------- 4c. M8：软件源 GPG 信任链 ----------
mkdir -p /out/keys "$R/etc/niuzi-pkg"
GNUPGHOME="$(mktemp -d)"
export GNUPGHOME
chmod 700 "$GNUPGHOME"
if [ ! -f /out/keys/niuzios-signing-key.asc ]; then
    gpg --batch --pinentry-mode loopback --passphrase "" \
        --quick-gen-key "NiuziOs Package Signing Key" default default never
    gpg --armor --export-secret-keys > /out/keys/niuzios-signing-key.asc
else
    gpg --import /out/keys/niuzios-signing-key.asc
fi
gpg --armor --export > "$R/etc/niuzi-pkg/niuzios-pub.gpg"
chmod 644 "$R/etc/niuzi-pkg/niuzios-pub.gpg"
# 本地源 INDEX 也签名，和远程源走同一套验签逻辑
gpg --batch --yes --detach-sign "$R/var/niuzi/repo/INDEX"

# ---------- 4d. chrony 与日志目录 ----------
mkdir -p "$R/var/lib/chrony" "$R/var/log"

# ---------- 5. 自研内核 ----------
cp /out/bzImage-niuzios "$R/boot/vmlinuz"
if [ -f /out/vmlinuz-efi ]; then
    cp /out/vmlinuz-efi "$R/boot/vmlinuz.efi"
fi

# ---------- 5b. 接管登录横幅：删除 Alpine 默认静态 motd，用 profile.d 动态 motd ----------
rm -f "$R/etc/motd"

# ---------- 5b-1. 确保 SSH 加载 NiuziOS 加固片段 ----------
mkdir -p "$R/etc/ssh/sshd_config.d"
if ! grep -q '^Include /etc/ssh/sshd_config.d' "$R/etc/ssh/sshd_config" 2>/dev/null; then
    sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' "$R/etc/ssh/sshd_config"
fi
chmod 600 "$R/etc/ssh/sshd_config.d/"*.conf

# ---------- 5c. 清理 apk 缓存，避免损坏的索引导致 UNTRUSTED signature ----------
rm -rf "$R/var/cache/apk"/* "$R/etc/apk/cache" 2>/dev/null || true

echo "根文件系统组装完成：$R（$(du -sh "$R" | cut -f1)）"

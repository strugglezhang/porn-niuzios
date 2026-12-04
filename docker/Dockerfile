# NiuziOs 可复现构建环境（基于本地已有的 alpine，避免 Docker Hub 网络问题）
FROM alpine:3.20

# 双镜像源：USTC 主用，阿里云兜底，避免单点 DNS/网络抖动导致构建失败
RUN printf '%s\n' \
    'https://mirrors.ustc.edu.cn/alpine/v3.20/main' \
    'https://mirrors.ustc.edu.cn/alpine/v3.20/community' \
    'https://mirrors.aliyun.com/alpine/v3.20/main' \
    'https://mirrors.aliyun.com/alpine/v3.20/community' \
    > /etc/apk/repositories

# M0 需要：静态 busybox、预编译内核、initramfs 打包工具、QEMU(TCG 软件模拟)
# M1 预留：编译内核的工具链
RUN apk add --no-cache \
        bash \
        busybox-static \
        linux-virt \
        cpio \
        gzip \
        findutils \
        qemu-system-x86_64 \
        ca-certificates \
        build-base \
        linux-headers \
        bc \
        bison \
        flex \
        openssl-dev \
        elfutils-dev \
        xz \
        perl \
        # M2：磁盘分区、文件系统、引导器
        util-linux \
        e2fsprogs \
        syslinux \
        dosfstools \
        # M6：ISO 制作（isolinux 混合镜像）
        xorriso \
        # M7：SSH 远程登录验收客户端（sshpass 验证密码登录）
        openssh-client-default \
        sshpass \
        # M7：远程软件源验收用的迷你 HTTP 服务
        darkhttpd \
        # M8：UEFI 引导与签名验收
        grub-efi \
        grub-bios \
        ovmf \
        dosfstools \
        mtools \
        gnupg

WORKDIR /niuzios

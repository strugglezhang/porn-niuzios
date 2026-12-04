# NiuziOS 发布与下载说明

## 为什么 ISO 不在 git 仓库里

ISO 镜像单个约 292MB，属于构建产物，不适合放进 git（会让仓库膨胀、
克隆变慢）。代码仓库只保存源码，ISO 通过 **GitHub Releases** 分发，
这也是 Ubuntu、Alpine 等发行版的标准做法。

## 一、发布者：如何上传 ISO（网页方式，无需装工具）

1. 打开仓库主页：https://github.com/strugglezhang/porn-niuzios
2. 右侧点击 **Releases** → **Draft a new release**
3. Choose a tag：输入版本号，例如 `v1.0`，点 Create new tag
4. Release title 填：`NiuziOS 1.0`
5. 把 `dist/` 目录下的文件拖到附件区：
   - `niuzios-live.iso`（手动安装/救机）
   - `niuzios-autoinstall.iso`（开机自动安装，推荐普通用户）
   - `SHA256SUMS`（完整性校验）
6. 正文参考下方发布说明模板
7. 点 **Publish release**

## 二、发布说明模板

```
NiuziOS 1.0 —— 咱老百姓自己的轻量服务器系统

下载：
  - niuzios-autoinstall.iso  虚拟机自动安装（推荐）
  - niuzios-live.iso         手动安装 / 救援模式

登录：
  普通用户 niuzi / 密码 niuzios（root 仅支持密钥登录）

校验完整性：
  sha256sum -c SHA256SUMS

系统要求：
  x86_64，内存 ≥1GB，磁盘 ≥1GB
  支持 BIOS / UEFI，virtio / SATA / SCSI 磁盘
```

## 三、用户：如何下载并验证

在 Releases 页面下载 ISO 后，同目录放好 SHA256SUMS，执行：

```sh
sha256sum -c SHA256SUMS
# 显示 OK 即完整可信，FAILED 说明文件损坏或被篡改
```

系统内也可用自带命令验证：

```sh
niuzi verify niuzios-live.iso niuzios-live.iso.sha256
```

## 四、命令行方式（可选，装 gh 后）

```sh
brew install gh && gh auth login
gh release create v1.0 dist/*.iso dist/SHA256SUMS \
  --title "NiuziOS 1.0" --notes-file docs/RELEASE.md
```

## 五、其他分发渠道（备选）

- 内网/局域网：`python3 -m http.server 8000` 临时起下载服务
- 国内用户：可传阿里云 OSS / 腾讯云 COS 获得更快下载速度
- 物理介质：`dd if=niuzios-autoinstall.iso of=/dev/sdX bs=4M` 写 U 盘

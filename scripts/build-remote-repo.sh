#!/bin/sh
# M7：构建远程 HTTP 软件源示例（不装进系统，由 HTTP 服务动态提供）
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

docker run --rm \
    -v "$ROOT/build:/out" \
    -v "$ROOT/src:/src:ro" \
    niuzios-builder:m0 sh -eu -c '
mkdir -p /out/remote-repo
work=$(mktemp -d)
cp -a /src/pkg/examples/niuzi-neofetch/. "$work/"
chmod +x "$work/payload/usr/bin/niuzi-neofetch"
# 临时借用包管理器的 build/index 能力
mkdir -p /tmp/bin
cp /src/pkg/niuzi-pkg /tmp/bin/niuzi-pkg
chmod +x /tmp/bin/niuzi-pkg
/tmp/bin/niuzi-pkg build "$work" /out/remote-repo
/tmp/bin/niuzi-pkg index /out/remote-repo

# 用 NiuziOs 发行版私钥给远程源签名，客户端只信任内置公钥
GNUPGHOME=$(mktemp -d)
export GNUPGHOME
chmod 700 "$GNUPGHOME"
gpg --batch --quiet --import /out/keys/niuzios-signing-key.asc
gpg --batch --yes --detach-sign /out/remote-repo/INDEX
rm -rf "$work"
ls -lh /out/remote-repo
'

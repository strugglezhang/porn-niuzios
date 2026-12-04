#!/bin/sh
# NiuziOS 发布产物签名：生成 sha256 校验和并用 GPG 签名
# 用法：release-sign.sh <ISO 文件或目录>
# 产物：<iso>.sha256、<iso>.sha256.asc
set -eu

TARGET="${1:?用法: release-sign.sh <ISO 路径>}"

# 目录则处理其中所有 ISO
if [ -d "$TARGET" ]; then
    for iso in "$TARGET"/*.iso; do
        [ -f "$iso" ] && sh "$0" "$iso"
    done
    exit 0
fi

[ -f "$TARGET" ] || { echo "文件不存在: $TARGET" >&2; exit 1; }

cd "$(dirname "$TARGET")"
ISO=$(basename "$TARGET")

echo "==> 生成 SHA256 校验和: $ISO.sha256"
sha256sum "$ISO" > "$ISO.sha256"
cat "$ISO.sha256"

if gpg --list-secret-keys >/dev/null 2>&1; then
    echo "==> GPG 签名: $ISO.sha256.asc"
    gpg --batch --yes --armor --detach-sign \
        --output "$ISO.sha256.asc" "$ISO.sha256"
    gpg --verify "$ISO.sha256.asc" "$ISO.sha256" && echo "签名验证通过"
else
    echo "!! 未找到 GPG 私钥，跳过签名（仅生成校验和）"
fi

echo "==> 完成: $ISO"

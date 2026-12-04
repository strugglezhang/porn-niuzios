#!/bin/sh
# 在构建容器内执行：编译示例程序并打包 .npkg 到指定软件源目录
# 用法：build-packages.sh <src/pkg 目录> <输出 repo 目录> <niuzi-pkg 路径>
set -eu

PKG_SRC="$1"
REPO_DIR="$2"
PKG_TOOL="$3"

mkdir -p "$REPO_DIR"

# niuzi-hello：C 程序静态编译（musl），放入 payload 后打包
work="$(mktemp -d)"
mkdir -p "$work/payload/usr/bin"
gcc -O2 -static -o "$work/payload/usr/bin/niuzi-hello" "$PKG_SRC/examples/niuzi-hello/hello.c"
cp "$PKG_SRC/examples/niuzi-hello/control" "$work/control"
"$PKG_TOOL" build "$work" "$REPO_DIR"
rm -rf "$work"

# niuzi-fortune：纯 shell 包，拷到可写暂存目录再补可执行位（源码挂载可能只读）
fw="$(mktemp -d)"
cp -a "$PKG_SRC/examples/niuzi-fortune/." "$fw/"
chmod +x "$fw/payload/usr/bin/niuzi-fortune"
"$PKG_TOOL" build "$fw" "$REPO_DIR"
rm -rf "$fw"

"$PKG_TOOL" index "$REPO_DIR"
echo "软件源内容："; ls -l "$REPO_DIR"

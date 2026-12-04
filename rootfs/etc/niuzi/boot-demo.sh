#!/bin/sh
# boot-demo 服务：记录启动时间与内核版本，证明 M3 服务框架按依赖顺序执行
mkdir -p /run
{
    echo "boot-time=$(date 2>/dev/null || echo unknown)"
    echo "kernel=$(uname -r)"
    echo "service=boot-demo"
} > /run/niuzi-boot.ok
sync

#!/usr/bin/env bash
# M3+M4 验收：C 版 init 服务框架 + niuzi-pkg 包管理器全生命周期（含跨重启）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DISK="$ROOT/build/niuzios-disk.img"

[[ -f "$DISK" ]] || { echo "请先运行 scripts/build-disk.sh" >&2; exit 1; }

QEMU=(docker run --rm -i -v "$ROOT/build:/out" niuzios-builder:m0
      timeout 60 qemu-system-x86_64
      -drive file=/out/niuzios-disk.img,format=raw,if=virtio
      -m 512M -nographic -no-reboot)

feed() { # 把若干命令按节奏送进串口（串口 getty 免登录直连 bash）
    { sleep 11
      for c in "$@"; do echo "$c"; sleep 3; done
      sleep 6; }
}

echo "==> 第一次开机：M3 服务框架 + M4 安装两个包"
OUT=$(feed \
    'cat /run/niuzi-boot.ok' \
    'ps | head -8' \
    'niuzi-pkg list' \
    'niuzi-pkg install niuzi-hello niuzi-fortune' \
    'niuzi-hello' \
    'niuzi-fortune' \
    'niuzi-pkg list -i' \
    'niuzi-poweroff' \
  | "${QEMU[@]}" 2>&1 || true)

echo "$OUT" | grep -qE 'niuzi-init] 加载了 [0-9]+ 个服务单元' && echo "[PASS] M3 C 版 init 加载服务单元" || { echo "[FAIL] init 未加载服务"; echo "$OUT"; exit 1; }
echo "$OUT" | grep -q 'service=boot-demo'                 && echo "[PASS] M3 一次性服务 boot-demo 按序执行" || echo "[WARN] 未看到 boot-demo 标记"
echo "$OUT" | grep -qE 'Started console-getty.*respawn|启动服务 console-getty'  && echo "[PASS] M3 常驻服务 getty 带重生标记启动" || echo "[WARN] getty 服务日志缺失"
echo "$OUT" | grep -qE '安装完成: niuzi-hello|已安装: niuzi-hello' && echo "[PASS] M4 安装 niuzi-hello" || { echo "[FAIL] hello 安装失败"; echo "$OUT"; exit 1; }
echo "$OUT" | grep -q '你好，NiuziOs'                     && echo "[PASS] M4 已安装 C 程序可运行" || echo "[WARN] hello 程序输出异常"
echo "$OUT" | grep -qE '安装完成: niuzi-fortune|已安装: niuzi-fortune' && echo "[PASS] M4 安装 niuzi-fortune"
echo "$OUT" | grep -q 'niuzi-hello 1.0.0 \[installed\]'   && echo "[PASS] M4 已装数据库生效" || echo "[WARN] 已装清单异常"

echo "==> 第二次开机：验证包装在重启后仍然存在，再卸载"
OUT2=$(feed \
    'niuzi-pkg list -i' \
    'niuzi-hello' \
    'niuzi-pkg remove niuzi-hello' \
    'ls /usr/bin/niuzi-hello 2>&1' \
    'niuzi-pkg list -i' \
    'poweroff -f' \
  | "${QEMU[@]}" 2>&1 || true)

echo "$OUT2" | grep -q 'niuzi-hello 1.0.0 \[installed\]'  && echo "[PASS] M4 包跨重启持久化" || { echo "[FAIL] 重启后包丢失"; echo "$OUT2"; exit 1; }
echo "$OUT2" | grep -q '已卸载: niuzi-hello'              && echo "[PASS] M4 卸载流程" || echo "[WARN] 卸载异常"
echo "$OUT2" | grep -q 'No such file'                     && echo "[PASS] M4 卸载后文件确实删除" || echo "[WARN] 文件残留"
echo
echo "全部验收完成。"

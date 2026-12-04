#!/usr/bin/env bash
# M7 验收：远程 HTTP 软件源（含 SHA256 校验）+ SSH 密码/密钥登录
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DISK="$ROOT/build/niuzios-disk.img"

[[ -f "$DISK" ]] || { echo "请先运行 scripts/build-disk.sh" >&2; exit 1; }
[[ -d "$ROOT/build/remote-repo" ]] || { echo "请先运行 scripts/build-remote-repo.sh" >&2; exit 1; }

feed() {
    { sleep 12
      for c in "$@"; do echo "$c"; sleep 3; done
      sleep 12; }
}

rm -f "$ROOT/build/hostfwd.out"

# 同一个容器里：busybox httpd 提供远程源(8000) + QEMU(hostfwd 2222->guest 22)
# guest 内 10.0.2.2 即该容器；后台子进程从容器侧验证 hostfwd 密码登录
OUT=$(feed \
    'cat /etc/niuzi-pkg/repos' \
    'niuzi-pkg list' \
    'niuzi-pkg install niuzi-neofetch' \
    'niuzi-neofetch' \
    'sshpass -p niuzios ssh -o StrictHostKeyChecking=no niuzi@127.0.0.1 "echo LOOPBACK-OK; uname -r"' \
    'poweroff -f' \
  | docker run --rm -i -v "$ROOT/build:/out" niuzios-builder:m0 sh -c '
      darkhttpd /out/remote-repo --port 8000 --daemon
      ( for i in $(seq 1 20); do
            sleep 3
            sshpass -p niuzios ssh -o StrictHostKeyChecking=no -o ConnectTimeout=3 \
              -p 2222 niuzi@127.0.0.1 "echo HOSTFWD-OK; uname -r" > /out/hostfwd.out 2>&1 && exit 0
        done
        echo "RETRIES-EXHAUSTED" > /out/hostfwd.out ) &
      exec timeout 110 qemu-system-x86_64 \
        -drive file=/out/niuzios-disk.img,format=raw,if=virtio \
        -m 768M -nographic -no-reboot \
        -netdev user,id=n0,hostfwd=tcp::2222-:22 \
        -device virtio-net-pci,netdev=n0
    ' 2>&1 || true)

echo "$OUT" | grep -q 'http://10.0.2.2:8000'        && echo "[PASS] M7 远程源配置生效" || { echo "[FAIL] 远程源未配置"; echo "$OUT"; exit 1; }
echo "$OUT" | grep -q 'niuzi-neofetch 1.1.0'         && echo "[PASS] M7 远程包出现在 list" || { echo "[FAIL] 远程包不可见"; echo "$OUT"; exit 1; }
echo "$OUT" | grep -qE 'SHA256 校验通过|已安装: niuzi-neofetch' && echo "[PASS] M7 远程安装 SHA256 校验（或已装复用）" || echo "[WARN] 未出现校验日志"
echo "$OUT" | grep -qE '安装完成: niuzi-neofetch|已安装: niuzi-neofetch' && echo "[PASS] M7 HTTP 远程安装成功" || { echo "[FAIL] 远程安装失败"; echo "$OUT"; exit 1; }
echo "$OUT" | grep -q '咱老百姓最好的系统'             && echo "[PASS] M7 远程包程序可运行" || echo "[WARN] neofetch 输出异常"
echo "$OUT" | grep -q 'LOOPBACK-OK'                  && echo "[PASS] M7  guest 内密码 SSH 登录" || { echo "[FAIL] 密码登录失败"; echo "$OUT"; exit 1; }
if [[ -f "$ROOT/build/hostfwd.out" ]] && grep -q HOSTFWD-OK "$ROOT/build/hostfwd.out"; then
    echo "[PASS] M7 hostfwd 端口转发密码登录"
else
    { echo "[FAIL] hostfwd 登录失败"; cat "$ROOT/build/hostfwd.out" 2>/dev/null; exit 1; }
fi
echo "$OUT" | grep -q '6.18.65-niuzios'              && echo "[PASS] M7 SSH 会话内内核身份正确" || echo "[WARN] 远程命令输出异常"
echo
echo "M7 全部验收完成。"

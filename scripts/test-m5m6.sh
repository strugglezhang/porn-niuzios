#!/usr/bin/env bash
# M5+M6 验收：
#   M5：virtio-net + DHCP 拿地址 + 真实联网
#   M6：live ISO 启动 -> niuzi-install 装入空白磁盘 -> 从该磁盘启动新系统
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DISK="$ROOT/build/niuzios-disk.img"
ISO="$ROOT/build/niuzios-live.iso"
TARGET="$ROOT/build/target-disk.img"

[[ -f "$DISK" && -f "$ISO" ]] || { echo "请先运行 build-disk.sh 与 build-iso.sh" >&2; exit 1; }

NET=(-netdev user,id=n0 -device virtio-net-pci,netdev=n0)

qemu() { # 公共 QEMU 调用，参数透传
    docker run --rm -i -v "$ROOT/build:/out" niuzios-builder:m0 \
        timeout 260 qemu-system-x86_64 -m 768M -nographic -no-reboot "$@"
}

feed() { { sleep 10; for c in "$@"; do echo "$c"; sleep 2; done; sleep 5; }; }
# 串口在系统服务初始化期容易吞字符，先唤醒 shell，再发送完整安装命令
feed_install() { { sleep 14; echo; sleep 2; echo "$1"; sleep 95; echo "$2"; sleep 8; }; }

echo "========== M5：硬盘版系统联网 =========="
OUT=$(feed \
    'ip addr show eth0' \
    'cat /etc/resolv.conf' \
    'wget -qO- http://example.com/ | head -1' \
    'poweroff -f' \
  | qemu -drive file=/out/niuzios-disk.img,format=raw,if=virtio "${NET[@]}" 2>&1 || true)

echo "$OUT" | grep -q '10.0.2.15'        && echo "[PASS] M5 DHCP 拿到 10.0.2.15" || { echo "[FAIL] 未拿到 DHCP 地址"; echo "$OUT" | tail -20; exit 1; }
echo "$OUT" | grep -q 'nameserver'       && echo "[PASS] M5 DNS 配置下发" || echo "[WARN] resolv.conf 异常"
echo "$OUT" | grep -q 'Example Domain'   && echo "[PASS] M5 真实外网 HTTP 访问" || { echo "[FAIL] 外网访问失败"; echo "$OUT" | tail -20; exit 1; }

echo
echo "========== M6：制作空白目标磁盘 =========="
# 双引导布局：511MB 根分区 + 128MB ESP，目标盘至少 640MB
docker run --rm -v "$ROOT/build:/out" niuzios-builder:m0 \
    truncate -s 640M /out/target-disk.img

echo "========== M6：live ISO 启动并执行安装器 =========="
OUT2=$(feed_install 'niuzi-install /dev/vda' 'poweroff -f' \
  | qemu -cdrom /out/niuzios-live.iso -boot d \
         -drive file=/out/target-disk.img,format=raw,if=virtio "${NET[@]}" 2>&1 || true)

echo "$OUT2" | grep -q '安装完成' && echo "[PASS] M6 安装器报告完成" || { echo "[FAIL] 安装器未完成"; echo "$OUT2" | tail -30; exit 1; }

echo
echo "========== M6：从新装磁盘启动（无 ISO）=========="
OUT3=$(feed \
    'uname -r' \
    'niuzi-pkg list' \
    'ip addr show eth0' \
    'cat /etc/os-release | head -2' \
    'poweroff -f' \
  | qemu -drive file=/out/target-disk.img,format=raw,if=virtio "${NET[@]}" 2>&1 || true)

echo "$OUT3" | grep -q '6.18.65-niuzios'            && echo "[PASS] M6 新系统自研内核启动" || { echo "[FAIL] 新装系统内核异常"; echo "$OUT3" | tail -25; exit 1; }
echo "$OUT3" | grep -q 'niuzi-hello 1.0.0'          && echo "[PASS] M6 软件源随安装落地" || echo "[WARN] 软件源缺失"
echo "$OUT3" | grep -q '10.0.2.15'                  && echo "[PASS] M6 新系统网络可用" || echo "[WARN] 新系统未联网"
echo "$OUT3" | grep -q 'NAME="NiuziOs"'             && echo "[PASS] M6 系统身份正确" || echo "[WARN] os-release 异常"

echo
echo "全部验收完成。安装产物：build/target-disk.img"

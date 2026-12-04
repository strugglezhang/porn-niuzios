#!/usr/bin/env bash
# M8：OVMF 真 UEFI 固件启动验收（磁盘 + live ISO）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DISK="$ROOT/build/niuzios-disk.img"
ISO="$ROOT/build/niuzios-live.iso"

[[ -f "$DISK" && -f "$ISO" ]] || { echo "请先运行 build-disk.sh 和 build-iso.sh" >&2; exit 1; }

qemu_uefi() {
    docker run --rm -i -v "$ROOT/build:/out" niuzios-builder:m0 sh -c '
        cp /usr/share/OVMF/OVMF_CODE.fd /out/ovmf-code.fd
        cp /usr/share/OVMF/OVMF_VARS.fd /out/ovmf-vars.fd
        exec timeout 75 qemu-system-x86_64 \
            -machine q35 \
            -drive if=pflash,format=raw,readonly=on,file=/out/ovmf-code.fd \
            -drive if=pflash,format=raw,file=/out/ovmf-vars.fd \
            "$@" \
            -m 768M -nographic -no-reboot \
            -netdev user,id=n0 -device virtio-net-pci,netdev=n0
    ' sh "$@"
}

echo "==> UEFI 测试 1：从安装磁盘启动"
OUT=$( { sleep 22; echo 'echo UEFI-DISK-OK'; sleep 1; echo 'test -d /sys/firmware/efi && echo EFI-RUNTIME-OK'; sleep 1; \
         echo 'uname -r'; sleep 1; echo 'poweroff -f'; sleep 6; } | \
       qemu_uefi -drive file=/out/niuzios-disk.img,format=raw,if=virtio 2>&1 || true)

echo "$OUT" | grep -q 'UEFI-DISK-OK'          && echo "[PASS] UEFI 磁盘启动到 shell" || { echo "[FAIL] UEFI 磁盘启动失败"; echo "$OUT" | tail -40; exit 1; }
echo "$OUT" | grep -q 'EFI-RUNTIME-OK'        && echo "[PASS] UEFI 运行时服务可用（/sys/firmware/efi）" || echo "[WARN] 未看到 EFI 运行时目录"
echo "$OUT" | grep -q '6.18.65-niuzios'       && echo "[PASS] UEFI 加载自研内核" || echo "[WARN] 内核版本未匹配"

echo "==> UEFI 测试 2：从 live ISO 启动"
OUT2=$( { sleep 25; echo 'echo UEFI-ISO-OK'; sleep 1; echo 'test -d /sys/firmware/efi && echo ISO-EFI-RUNTIME-OK'; sleep 1; \
          echo 'command -v niuzi-install'; sleep 1; echo 'poweroff -f'; sleep 6; } | \
        qemu_uefi -cdrom /out/niuzios-live.iso -boot d 2>&1 || true)

echo "$OUT2" | grep -q 'UEFI-ISO-OK'          && echo "[PASS] UEFI live ISO 启动到 shell" || { echo "[FAIL] UEFI ISO 启动失败"; echo "$OUT2" | tail -50; exit 1; }
echo "$OUT2" | grep -q 'ISO-EFI-RUNTIME-OK'   && echo "[PASS] ISO 环境具备 UEFI 运行时" || echo "[WARN] ISO EFI 运行时目录缺失"
echo "$OUT2" | grep -q '/usr/sbin/niuzi-install' && echo "[PASS] live 环境自带安装器" || echo "[WARN] 安装器路径异常"

rm -f "$ROOT/build/ovmf-code.fd" "$ROOT/build/ovmf-vars.fd"
echo "UEFI 验收完成。"

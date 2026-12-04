# NiuziOS 动态登录信息：登录时实时展示系统状态
# 仅在交互式登录 shell 输出，脚本执行时不打扰
case $- in
    *i*) ;;
      *) return 0 2>/dev/null || exit 0 ;;
esac

# 静态 ASCII logo（figlet standard 字体）
cat <<'LOGO'
 _   _ ___ _   _ ________ ___  ____
| \ | |_ _| | | |__  /_ _/ _ \/ ___|
|  \| || || | | | / / | | | | \___ \
| |\  || || |_| |/ /_ | | |_| |___) |
|_| \_|___|\___//____|___\___/|____/
LOGO

# 取系统信息，命令缺失时优雅降级
KERNEL="$(uname -r 2>/dev/null)"
HOST="$(hostname 2>/dev/null)"
IP="$(ip -4 addr show eth0 2>/dev/null | awk '/inet /{print $2}' | cut -d/ -f1)"
[ -z "$IP" ] && IP="(未联网)"

MEM="$(free -m 2>/dev/null | awk '/Mem:/{printf "%sMB / %sMB", $3, $2}')"
[ -z "$MEM" ] && MEM="N/A"

ROOTFS="$(df -h / 2>/dev/null | awk 'NR==2{printf "%s / %s (%s)", $3, $2, $5}')"
[ -z "$ROOTFS" ] && ROOTFS="N/A"

LOAD="$(awk '{print $1","$2","$3}' /proc/loadavg 2>/dev/null)"
SVC="$(ls /etc/niuzi/services/*.svc 2>/dev/null | wc -l | tr -d ' ')"
UPTIME="$(awk '{printf "%d天%d小时", int($1/86400), int(($1%86400)/3600)}' /proc/uptime 2>/dev/null)"

printf '  \033[1;36m%s\033[0m  轻量级 Linux 服务器系统\n' "NiuziOS"
echo  "  -------------------------------------------------"
printf "  主机名 : %-28s 内核: %s\n" "$HOST" "$KERNEL"
printf "  IP 地址: %-28s 负载: %s\n" "$IP" "$LOAD"
printf "  内存   : %-28s 运行: %s 个服务\n" "$MEM" "$SVC"
printf "  根分区 : %-28s 在线: %s\n" "$ROOTFS" "$UPTIME"
echo  "  -------------------------------------------------"
echo  "  apk add <pkg> 装软件 | niuzi-pkg list 自研源 | niuzi-doctor 一键巡检"
echo

# 登录后自动展示系统信息（可在 ~/.hidemotd 关闭）
if [ ! -f "$HOME/.hidemotd" ] && command -v niuzi-fetch >/dev/null 2>&1; then
    niuzi-fetch
fi

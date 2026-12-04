# NiuziOs 全局 bash 环境（服务器风格）

# /usr/local/bin 优先，确保 NiuziOS 包装器（如 apk）覆盖系统同名命令
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# 语言与默认编辑器
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
export EDITOR=vim
export VISUAL=vim
export PAGER=less

# 历史记录：加大容量、多终端安全追加、带时间戳
export HISTSIZE=10000
export HISTFILESIZE=20000
export HISTCONTROL=ignoredups:erasedups
export HISTTIMEFORMAT="%F %T  "
shopt -s histappend

# 常用别名
alias ll='ls -alF --color=auto'
alias la='ls -A --color=auto'
alias l='ls -CF --color=auto'
alias grep='grep --color=auto'
alias fgrep='fgrep --color=auto'
alias egrep='egrep --color=auto'
alias ..='cd ..'
alias ...='cd ../..'
alias df='df -h'
alias du='du -h'
alias free='free -h'
alias ports='ss -tlnp'
alias myip='ip -4 addr show eth0 | grep -oP "(?<=inet\s)\d+(\.\d+){3}"'

# less 支持颜色和二进制安全
export LESS=-R

# 服务器风格提示符：用户@主机(绿色) 路径(蓝色) 权限符号
if [ "$(id -u)" -eq 0 ]; then
    PS1='\[\e[1;31m\]\u@\h\[\e[0m\]:\[\e[1;34m\]\w\[\e[0m\]# '
else
    PS1='\[\e[1;32m\]\u@\h\[\e[0m\]:\[\e[1;34m\]\w\[\e[0m\]\$ '
fi

/*
 * NiuziOs init —— NiuziOs 的 1 号进程 (PID 1)
 *
 * 职责：
 *   1. 挂载 proc/sysfs/devtmpfs/devpts/tmpfs/run，设置主机名，根分区 remount rw
 *   2. 读取 /etc/niuzi/services/*.svc 服务单元，按 AFTER 依赖拓扑排序启动
 *   3. RESPAWN=yes 的服务崩溃后自动重生；回收所有僵尸进程
 *   4. 收到 SIGUSR2 优雅关机：停服务 -> sync -> poweroff
 *
 * 编译：gcc -O2 -static -o init init.c
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <errno.h>
#include <signal.h>
#include <dirent.h>
#include <fcntl.h>
#include <sys/mount.h>
#include <sys/reboot.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <stdarg.h>

#define SVC_DIR      "/etc/niuzi/services"
#define MOTD_PATH    "/etc/motd"
#define MAX_SVCS     32
#define MAX_LINE     512
#define MAX_ARGS     16

static volatile sig_atomic_t g_shutdown = 0;
static volatile sig_atomic_t g_chld = 0;

struct svc {
    char name[64];
    char after[64];     /* 依赖的服务名，空串表示无依赖 */
    char exec[256];     /* 命令行，按空白拆分为 argv */
    char stop[256];
    int  respawn;       /* 1=常驻服务，退出后重生 */
    int  console;       /* 1=允许写控制台(getty)，0=输出重定向到日志 */
    int  started;       /* 拓扑排序标记 */
    pid_t pid;          /* 常驻服务的运行 pid，-1 表示未运行 */
};

static struct svc g_svcs[MAX_SVCS];
static int g_nsvcs = 0;

static void logmsg(const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    dprintf(STDOUT_FILENO, "[niuzi-init] ");
    vdprintf(STDOUT_FILENO, fmt, ap);
    dprintf(STDOUT_FILENO, "\n");
    va_end(ap);
}

/* 彩色输出辅助：仅在 isatty 终端启用颜色 */
static int use_color(void)
{
    static int cached = -1;
    if (cached < 0)
        cached = isatty(STDOUT_FILENO) ? 1 : 0;
    return cached;
}
static void c_puts(const char *color, const char *text)
{
    if (use_color())
        dprintf(STDOUT_FILENO, "%s%s\033[0m", color, text);
    else
        dprintf(STDOUT_FILENO, "%s", text);
}
#define COL_GREEN "\033[1;32m"
#define COL_RED   "\033[1;31m"
#define COL_CYAN  "\033[1;36m"
#define COL_DIM   "\033[0;90m"

static void on_signal(int sig)
{
    if (sig == SIGCHLD) g_chld = 1;
    else                g_shutdown = 1;
}

static void do_mount(const char *src, const char *target, const char *fstype)
{
    mkdir(target, 0755);
    if (mount(src, target, fstype, 0, NULL) != 0 && errno != EBUSY)
        logmsg("WARN: mount %s -> %s 失败: %s", src, target, strerror(errno));
}

static void split_argv(char *cmd, char **argv, int max)
{
    int i = 0;
    char *p = strtok(cmd, " \t");
    while (p && i < max - 1) {
        argv[i++] = p;
        p = strtok(NULL, " \t");
    }
    argv[i] = NULL;
}

static void parse_svc(const char *path, struct svc *s)
{
    FILE *f = fopen(path, "r");
    if (!f) return;
    char line[MAX_LINE];
    memset(s, 0, sizeof(*s));
    s->pid = -1;
    while (fgets(line, sizeof(line), f)) {
        char *eq = strchr(line, '=');
        if (!eq || line[0] == '#') continue;
        *eq = 0;
        char *key = line, *val = eq + 1;
        val[strcspn(val, "\r\n")] = 0;
        if      (!strcmp(key, "NAME"))    strncpy(s->name, val, sizeof(s->name) - 1);
        else if (!strcmp(key, "AFTER"))   strncpy(s->after, val, sizeof(s->after) - 1);
        else if (!strcmp(key, "EXEC"))    strncpy(s->exec, val, sizeof(s->exec) - 1);
        else if (!strcmp(key, "STOP"))    strncpy(s->stop, val, sizeof(s->stop) - 1);
        else if (!strcmp(key, "RESPAWN")) s->respawn = (!strcmp(val, "yes"));
        else if (!strcmp(key, "CONSOLE")) s->console = (!strcmp(val, "yes"));
    }
    fclose(f);
}

static pid_t spawn_exec(const char *cmdline, int on_console)
{
    char buf[256];
    char *argv[MAX_ARGS];
    strncpy(buf, cmdline, sizeof(buf) - 1);
    buf[sizeof(buf) - 1] = 0;
    split_argv(buf, argv, MAX_ARGS);
    if (!argv[0]) return -1;

    pid_t pid = fork();
    if (pid == 0) {
        if (!on_console) {
            /* 非控制台服务：stdin 接 /dev/null，stdout/stderr 进服务日志，
               避免开机阶段把 tty1 的 login 提示顶掉 */
            int devnull = open("/dev/null", O_RDWR);
            if (devnull < 0)
                _exit(127);
            dup2(devnull, STDIN_FILENO);
            int logfd = open("/var/log/niuzi-services.log",
                             O_WRONLY | O_CREAT | O_APPEND, 0644);
            /* 日志打不开时退回 /dev/null，保证 fd 1/2 始终有效 */
            if (logfd < 0)
                logfd = devnull;
            dup2(logfd, STDOUT_FILENO);
            dup2(logfd, STDERR_FILENO);
            if (devnull > STDERR_FILENO) close(devnull);
            if (logfd > STDERR_FILENO && logfd != devnull) close(logfd);
        }
        execvp(argv[0], argv);
        logmsg("FATAL: exec %s 失败: %s", argv[0], strerror(errno));
        _exit(127);
    }
    return pid;
}

static struct svc *find_svc(const char *name)
{
    for (int i = 0; i < g_nsvcs; i++)
        if (!strcmp(g_svcs[i].name, name)) return &g_svcs[i];
    return NULL;
}

/* 按 AFTER 依赖做拓扑排序后依次启动；无依赖的先跑，每轮推进一批 */
static void start_services(void)
{
    int done = 0, rounds = 0;
    int ok_count = 0, fail_count = 0;
    while (done < g_nsvcs && rounds++ < g_nsvcs + 1) {
        int progress = 0;
        for (int i = 0; i < g_nsvcs; i++) {
            struct svc *s = &g_svcs[i];
            if (s->started) continue;
            if (s->after[0] && (!find_svc(s->after) || !find_svc(s->after)->started))
                continue;

            /* 彩色状态行：[ OK ] 服务名 */
            c_puts(COL_GREEN, "[  OK  ] ");
            dprintf(STDOUT_FILENO, "Started %s", s->name);
            if (s->respawn)
                c_puts(COL_DIM, " (respawn)");
            dprintf(STDOUT_FILENO, "\n");
            if (s->respawn) {
                s->pid = spawn_exec(s->exec, s->console);
                if (s->pid > 0) ok_count++; else fail_count++;
            } else {
                pid_t pid = spawn_exec(s->exec, s->console);
                int st;
                waitpid(pid, &st, 0);
                if (WIFEXITED(st) && WEXITSTATUS(st) != 0)
                    logmsg("WARN: 服务 %s 退出码 %d", s->name, WEXITSTATUS(st));
            }
            s->started = 1;
            done++;
            progress = 1;
        }
        if (!progress) {
            logmsg("FATAL: 服务依赖存在环或缺失，剩余 %d 个未启动", g_nsvcs - done);
            break;
        }
    }
    /* 启动完成横幅 */
    dprintf(STDOUT_FILENO, "\n");
    c_puts(COL_CYAN, "  ============================================\n");
    c_puts(COL_CYAN, "    NiuziOS 1.0  ");
    c_puts(COL_GREEN, "系统就绪");
    dprintf(STDOUT_FILENO, "  (%d 个服务已启动)\n", done);
    c_puts(COL_CYAN, "  ============================================\n\n");
}

static void reap_and_respawn(void)
{
    int status;
    pid_t pid;
    while ((pid = waitpid(-1, &status, WNOHANG)) > 0) {
        for (int i = 0; i < g_nsvcs; i++) {
            struct svc *s = &g_svcs[i];
            if (s->respawn && s->pid == pid) {
                if (!g_shutdown) {
                    logmsg("服务 %s 异常退出(pid=%d)，1 秒后重生", s->name, pid);
                    sleep(1);
                    s->pid = spawn_exec(s->exec, s->console);
                } else {
                    s->pid = -1;
                }
            }
        }
    }
}

static void show_motd(void)
{
    int fd = open(MOTD_PATH, O_RDONLY);
    if (fd < 0) return;
    char buf[1024];
    ssize_t n;
    while ((n = read(fd, buf, sizeof(buf))) > 0)
        write(STDOUT_FILENO, buf, n);
    close(fd);
}

static void power_off(void)
{
    logmsg("开始优雅关机……");
    for (int i = g_nsvcs - 1; i >= 0; i--) {
        struct svc *s = &g_svcs[i];
        if (s->respawn && s->pid > 0) {
            logmsg("停止常驻服务 %s", s->name);
            kill(s->pid, SIGTERM);
            sleep(1);
            kill(s->pid, SIGKILL);
        }
        if (s->stop[0]) {
            logmsg("执行 %s 的 STOP", s->name);
            pid_t p = spawn_exec(s->stop, 0);
            waitpid(p, NULL, 0);
        }
    }
    sync();
    logmsg("再见，NiuziOs 正在断电");
    reboot(RB_POWER_OFF);
}

int main(void)
{
    if (getpid() != 1)
        logmsg("WARN: 我不是 PID 1（当前 pid=%d），继续运行", getpid());

    /* 0. 兜底初始化标准描述符：部分平台（VirtualBox/物理机）启动时
       fd 0/1/2 未就绪，直接输出会触发 EBADF(bad file number) */
    if (open("/dev/null", O_RDWR) != 0) {
        int fd = open("/dev/null", O_RDWR);
        if (fd >= 0) dup2(fd, 0);
    }
    int consolefd = open("/dev/console", O_RDWR);
    if (consolefd >= 0) {
        if (fcntl(1, F_GETFD) == -1) dup2(consolefd, 1);
        if (fcntl(2, F_GETFD) == -1) dup2(consolefd, 2);
        if (fcntl(0, F_GETFD) == -1) dup2(consolefd, 0);
        if (consolefd > 2) close(consolefd);
    }

    /* 1. 虚拟文件系统与根分区 */
    do_mount("proc",    "/proc",    "proc");
    do_mount("sysfs",   "/sys",     "sysfs");
    do_mount("devtmpfs","/dev",     "devtmpfs");
    do_mount("tmpfs",   "/tmp",     "tmpfs");
    do_mount("tmpfs",   "/run",     "tmpfs");
    mkdir("/dev/pts", 0755);
    do_mount("devpts",  "/dev/pts", "devpts");
    mount(NULL, "/", NULL, MS_REMOUNT | MS_RDONLY, NULL); /* 先按 ro 接住状态 */
    mount(NULL, "/", NULL, MS_REMOUNT, NULL);             /* 再 remount rw */

    /* 2. 主机名 */
    int hf = open("/etc/hostname", O_RDONLY);
    if (hf >= 0) {
        char host[64] = {0};
        ssize_t n = read(hf, host, sizeof(host) - 1);
        close(hf);
        if (n > 0) {
            host[strcspn(host, "\r\n")] = 0;
            sethostname(host, strlen(host));
        }
    }

    /* 3. 信号：子进程退出回收，USR2/INT/PWR 触发关机 */
    struct sigaction sa = {0};
    sa.sa_handler = on_signal;
    sigaction(SIGCHLD, &sa, NULL);
    sigaction(SIGUSR2, &sa, NULL);
    sigaction(SIGINT,  &sa, NULL);
    sigaction(SIGPWR,  &sa, NULL);
    sigaction(SIGTERM, &sa, NULL);

    /* 4. 加载服务单元 */
    DIR *d = opendir(SVC_DIR);
    if (d) {
        struct dirent *de;
        while ((de = readdir(d)) && g_nsvcs < MAX_SVCS) {
            size_t len = strlen(de->d_name);
            if (len < 5 || strcmp(de->d_name + len - 4, ".svc")) continue;
            char path[128];
            snprintf(path, sizeof(path), "%s/%s", SVC_DIR, de->d_name);
            parse_svc(path, &g_svcs[g_nsvcs]);
            if (g_svcs[g_nsvcs].name[0] && g_svcs[g_nsvcs].exec[0])
                g_nsvcs++;
        }
        closedir(d);
    }
    logmsg("加载了 %d 个服务单元", g_nsvcs);

    /* 5. 依赖排序启动 + 品牌横幅 */
    start_services();
    show_motd();

    /* 6. PID 1 主循环：收僵尸、重生服务、等待关机信号 */
    while (!g_shutdown) {
        if (g_chld) { g_chld = 0; reap_and_respawn(); }
        pause();
        if (g_chld) { g_chld = 0; reap_and_respawn(); }
    }
    power_off();
    return 0;
}

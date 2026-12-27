#!/bin/bash
# 45 · PhxCPPC 守护（local.phxcppcd + phxcppcd.sh）
# 依据：60-wujiebar 的 install_wujiebar.sh 只在 plist 已存在时重启守护（否则 WARN）；
#       50-vcn-av1 的 install_av1_phxaccel.sh 第 2 步会 cp -p /Users/Shared/gpu/phxcppcd.sh，
#       该文件此前不存在会触发 set -e 中止。所以先在这里装好，后续步骤即可正常工作。
# 双击运行，或：sudo bash 45-cppc-daemon.command
set -u

DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/45-cppc-daemon-$(date +%Y%m%d-%H%M%S).log"
SRC="$DIR/../wujie14-mike/scripts/macos"
DAEMON_SRC="$SRC/phxcppcd.sh"
PLIST_SRC="$SRC/runtime/LaunchDaemons/local.phxcppcd.plist"
DAEMON_DST="/Users/Shared/gpu/phxcppcd.sh"
PLIST_DST="/Library/LaunchDaemons/local.phxcppcd.plist"
CTL="/Users/Shared/gpu/ctl"

{
echo "================================================================"
echo " Stage 45 · 安装 PhxCPPC 用户态守护（local.phxcppcd）"
echo " 源: $SRC"
echo " 日志: $LOG"
echo "================================================================"

if [ "$(id -u)" -ne 0 ]; then echo "✗ 需要 root：请双击运行或 sudo bash $0"; exit 1; fi
[ -f "$DAEMON_SRC" ] || { echo "✗ 找不到 $DAEMON_SRC"; exit 1; }
[ -f "$PLIST_SRC" ]  || { echo "✗ 找不到 $PLIST_SRC"; exit 1; }
bash -n "$DAEMON_SRC" || { echo "✗ phxcppcd.sh 语法错误"; exit 1; }
plutil -lint "$PLIST_SRC" >/dev/null || { echo "✗ plist 非法"; exit 1; }

CONSOLE_USER="$(stat -f%Su /dev/console 2>/dev/null || echo mike)"
[ "$CONSOLE_USER" = "root" ] && CONSOLE_USER="mike"

echo "== [1/4] 安装 phxcppcd.sh -> $DAEMON_DST"
install -m 0755 -o root -g wheel "$DAEMON_SRC" "$DAEMON_DST"
xattr -cr "$DAEMON_DST" 2>/dev/null || true
ls -l "$DAEMON_DST"

echo "== [2/4] 准备 ctl 目录（归桌面用户，750）"
mkdir -p "$CTL"
chown "${CONSOLE_USER}:staff" "$CTL"
chmod 750 "$CTL"
ls -ld "$CTL"

echo "== [3/4] 安装 LaunchDaemon -> $PLIST_DST"
install -m 0644 -o root -g wheel "$PLIST_SRC" "$PLIST_DST"
xattr -cr "$PLIST_DST" 2>/dev/null || true
launchctl bootout system/local.phxcppcd 2>/dev/null || true
launchctl bootstrap system "$PLIST_DST" 2>/dev/null || launchctl load -w "$PLIST_DST" 2>/dev/null || true
sleep 3
launchctl print system/local.phxcppcd >/dev/null 2>&1 && echo "LaunchDaemon: loaded" || echo "LaunchDaemon: (print 失败，继续查进程)"

echo "== [4/4] 状态检查"
echo "--- 进程 ---"
pgrep -fl phxcppcd.sh || true
echo "--- PhxCPPC sysctl ---"
sysctl debug.phx_cppc_supported debug.phx_cppc_enable debug.phx_cppc_epp debug.phx_cppc_boost 2>/dev/null
echo "--- phxcppcd 日志末尾 ---"
tail -8 /var/log/phxcppcd.log 2>/dev/null || echo "(无日志)"
echo "--- 状态文件 ---"
cat /Users/Shared/gpu/cppc-status 2>/dev/null || true
echo
echo "== 停止方式（出问题）：sudo launchctl bootout system/local.phxcppcd; sudo rm -f /Library/LaunchDaemons/local.phxcppcd.plist"
echo "================================================================"
echo "✅ Stage 45 完成。下一步：50-vcn-av1.command"
echo "日志: $LOG"
} 2>&1 | tee -a "$LOG"

read -n 1 -s -r -p "按任意键关闭..."
echo

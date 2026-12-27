#!/bin/bash
# 95 · 移除 WujieBar（保留 phxcppcd，因为 VCN/AV1 也用它）
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/95-remove-wujiebar-$(date +%Y%m%d-%H%M%S).log"
REAL_USER="${SUDO_USER:-$(stat -f '%Su' /dev/console 2>/dev/null)}"
UHOME="$(dscl . -read /Users/"$REAL_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

echo ">>> 停 WujieBar / 注销 LaunchAgent" | tee -a "$LOG"
pkill -x WujieBar 2>/dev/null || true
sudo launchctl bootout gui/"$(id -u "$REAL_USER")" "$UHOME/Library/LaunchAgents/com.wujie14.wujiebar.plist" 2>/dev/null || true
sudo rm -f "$UHOME/Library/LaunchAgents/com.wujie14.wujiebar.plist"
sudo rm -rf /Applications/WujieBar.app
echo "✅ WujieBar 已移除（phxcppcd 保留）。日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
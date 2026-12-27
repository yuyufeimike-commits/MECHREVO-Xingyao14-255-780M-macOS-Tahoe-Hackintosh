#!/bin/bash
# 60 · WujieBar 控制中心 + phxcppcd（零密码 ctl 桥）
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/60-wujiebar-$(date +%Y%m%d-%H%M%S).log"
R="$DIR/../wujie14-mike/scripts/macos"

echo "================================================================"
echo " Stage 60 · WujieBar + local.phxcppcd"
echo " 日志: $LOG"
echo "================================================================"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

sudo bash "$R/install_wujiebar.sh" 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}

echo "================================================================"
if [ "$RC" -eq 0 ]; then echo "✅ WujieBar 安装完成（免重启）。"; else echo "❌ 失败 rc=$RC 看日志"; fi
echo "日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
#!/bin/bash
# 30 · 状态验证（只读，打印 Tier1/Tier2 是否生效）
# 双击运行，或：bash 30-verify.command

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/30-verify-$(date +%Y%m%d-%H%M%S).log"

echo "日志: $LOG"
sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

sudo bash "$DIR/30-verify.sh" 2>&1 | tee -a "$LOG"

echo
echo "日志已保存: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
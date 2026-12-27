#!/bin/bash
# 94 · 回滚 Stage 70/71（原生 Metal → 回 RADV）
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/94-rollback-native-metal-$(date +%Y%m%d-%H%M%S).log"
R="$DIR/../wujie14-mike/scripts/macos"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

sudo bash "$R/switch_metal_driver.sh" --radv 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}
if [ "$RC" -eq 0 ]; then echo "✅ 已切回 RADV。重启一次最稳。"; else echo "❌ 失败 rc=$RC"; fi
echo "日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
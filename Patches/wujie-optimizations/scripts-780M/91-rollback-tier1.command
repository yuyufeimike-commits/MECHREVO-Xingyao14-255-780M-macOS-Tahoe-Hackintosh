#!/bin/bash
# 91 · 回滚 Tier 1（把 config.plist 还原到改 revpatch 之前）
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/91-rollback-tier1-$(date +%Y%m%d-%H%M%S).log"
SCRIPT="$DIR/../wujie14-mike/scripts/macos/fix_restrictevents_cpuname.sh"

echo "日志: $LOG"
sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }
sudo bash "$SCRIPT" --rollback 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}
echo
if [ "$RC" -eq 0 ]; then echo "✅ Tier1 已回滚。重启生效"; else echo "❌ 回滚失败 (rc=$RC) 看日志"; fi
echo "日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
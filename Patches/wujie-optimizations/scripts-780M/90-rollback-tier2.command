#!/bin/bash
# 90 · 回滚 Tier 2（把 NVMTLDriver / RADV 还原成替换前）
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/90-rollback-tier2-$(date +%Y%m%d-%H%M%S).log"
SCRIPT="$DIR/../wujie14-mike/scripts/macos/install_upstream_perf_pack.sh"

echo "日志: $LOG"
sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }
sudo bash "$SCRIPT" --rollback 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}
echo
if [ "$RC" -eq 0 ]; then echo "✅ Tier2 已回滚。建议重启一次"; else echo "❌ 回滚失败 (rc=$RC) 看日志"; fi
echo "日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
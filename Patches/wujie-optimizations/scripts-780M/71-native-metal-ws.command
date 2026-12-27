#!/bin/bash
# 71 · PhxNativeMetal 全系统启用（含 WindowServer）
# 仅当 70 的 apps-only 模式稳定后再跑。需要重启才全局统一。
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/71-native-metal-ws-$(date +%Y%m%d-%H%M%S).log"
R="$DIR/../wujie14-mike/scripts/macos"

echo "================================================================"
echo " Stage 71 · PhxNativeMetal 接管 WindowServer"
echo " 日志: $LOG"
echo "================================================================"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

sudo bash "$R/switch_metal_driver.sh" --upgrade-ws 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}

echo "================================================================"
if [ "$RC" -eq 0 ]; then
  echo "✅ 已启用（含 WindowServer）。请重启一次后观察。"
  echo "   回滚：94-rollback-native-metal.command"
else
  echo "❌ 失败 rc=$RC，看日志 / 94 回滚"
fi
echo "日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
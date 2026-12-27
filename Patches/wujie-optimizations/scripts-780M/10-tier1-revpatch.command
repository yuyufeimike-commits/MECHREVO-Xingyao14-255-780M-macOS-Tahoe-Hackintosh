#!/bin/bash
# 10 · Tier 1：修 revpatch（cpuname → sbvmm，revcpu 1→0）
# 依据：wujie14 fix_restrictevents_cpuname.sh（Acidanthera #2575 AppleSystemInfo SIGBUS）
# 双击运行，或：bash 10-tier1-revpatch.command

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/10-tier1-$(date +%Y%m%d-%H%M%S).log"
SCRIPT="$DIR/../wujie14-mike/scripts/macos/fix_restrictevents_cpuname.sh"

echo "================================================================"
echo " Tier 1 · revpatch 修复"
echo " 脚本: $SCRIPT"
echo " 日志: $LOG"
echo "================================================================"

if [ ! -f "$SCRIPT" ]; then
  echo "✗ 找不到 $SCRIPT —— 请确认 ../wujie14-mike 存在"
  read -n 1 -s -r -p "按任意键关闭..."
  exit 1
fi

sudo -v 2>&1 | tee -a "$LOG"
if [ "${PIPESTATUS[0]}" -ne 0 ]; then
  echo "✗ 管理员密码未通过"
  read -n 1 -s -r -p "按任意键关闭..."
  exit 1
fi

sudo bash "$SCRIPT" 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}

echo
echo "================================================================"
if [ "$RC" -eq 0 ]; then
  echo "✅ Tier 1 完成（退出码 0）。下一步：重启，然后运行 30-verify"
else
  echo "❌ Tier 1 失败（退出码 $RC）。把 $LOG 发给 AI 看"
fi
echo "日志: $LOG"
echo "================================================================"
read -n 1 -s -r -p "按任意键关闭..."
echo
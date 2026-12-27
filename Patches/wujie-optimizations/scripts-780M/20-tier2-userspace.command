#!/bin/bash
# 20 · Tier 2：用户态热替换（NVMTLDriver.bundle + libvulkan_radeon.dylib）
#  - PR #74 修 issue #63（WindowServer 40s 卡死）
#  - PR #68 fc DCE（冷启动卡顿） / #73 / #75 / SPIR-V barrier fix / PSO cache
#  - PR #67 RADV 去 6601 条 flat-namespace 弱绑定
# 免重启，可一键回滚：90-rollback-tier2.command
# 双击运行，或：bash 20-tier2-userspace.command

set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/20-tier2-$(date +%Y%m%d-%H%M%S).log"
SCRIPT="$DIR/../wujie14-mike/scripts/macos/install_upstream_perf_pack.sh"

echo "================================================================"
echo " Tier 2 · 用户态热替换（NVMTLDriver + RADV）"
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
  echo "✅ Tier 2 完成（退出码 0）。接着跑 30-verify 看结果。"
else
  echo "❌ Tier 2 退出码 $RC —— 先看日志末尾，再决定是否 90-rollback-tier2"
fi
echo "日志: $LOG"
echo "================================================================"
read -n 1 -s -r -p "按任意键关闭..."
echo
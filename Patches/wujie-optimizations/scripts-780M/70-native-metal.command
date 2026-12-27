#!/bin/bash
# 70 · PhxNativeMetal 原生 Metal 驱动（零 Vulkan）
#   --install  部署并校验（不激活）
#   --native   切换到原生 Metal（仅 App，WindowServer 仍走原厂 RADV）
# 如需 WindowServer 也切原生：之后跑 71-native-metal-ws.command
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/70-native-metal-$(date +%Y%m%d-%H%M%S).log"
R="$DIR/../wujie14-mike/scripts/macos"

echo "================================================================"
echo " Stage 70 · PhxNativeMetal（apps-only）"
echo " 日志: $LOG"
echo "================================================================"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

echo ">>> [1/3] switch_metal_driver.sh --install"
sudo bash "$R/switch_metal_driver.sh" --install 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}; [ "$RC" -eq 0 ] || { echo "❌ --install 失败"; read -n1 -s -r -p "按任意键关闭..."; exit 1; }

echo ">>> [2/3] switch_metal_driver.sh --native"
sudo bash "$R/switch_metal_driver.sh" --native 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}; [ "$RC" -eq 0 ] || { echo "❌ --native 失败"; read -n1 -s -r -p "按任意键关闭..."; exit 1; }

echo ">>> [3/3] verify_native_metal_release.sh --quick"
bash "$R/verify_native_metal_release.sh" --quick 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}

echo "================================================================"
if [ "$RC" -eq 0 ]; then
  echo "✅ PhxNativeMetal (apps-only) 已启用。跑个跑分/应用试试。"
  echo "   若正常，可再跑 71-native-metal-ws.command 把 WindowServer 也切过去"
  echo "   回滚：94-rollback-native-metal.command"
else
  echo "❌ 验证未通过 rc=$RC，看日志；可 94 回滚"
fi
echo "日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
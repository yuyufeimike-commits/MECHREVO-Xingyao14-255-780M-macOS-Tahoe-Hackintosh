#!/bin/bash
# 50 · Stage 4：VCN 4.0.2 全格式硬解 + 系统级 AV1（依赖 Stage 40 的 PhxAccel）
#   install_vcn.sh            → VCN 微码 / vcnup / VideoToolbox 三件套 / local.vcnboot
#   install_av1_phxaccel.sh   → PhxAccel debug.phx_av1_cap + phxcppcd.sh
# 需要重启一次。
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/50-vcn-av1-$(date +%Y%m%d-%H%M%S).log"
R="$DIR/../wujie14-mike/scripts/macos"

echo "================================================================"
echo " Stage 50 · VCN 4.0.2 + AV1 硬解"
echo " 日志: $LOG"
echo "================================================================"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

echo ">>> [1/2] install_vcn.sh"
sudo bash "$R/install_vcn.sh" 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}
if [ "$RC" -ne 0 ]; then
  echo "❌ install_vcn 失败 rc=$RC"; echo "日志: $LOG"; read -n 1 -s -r -p "按任意键关闭..."; exit 1
fi

echo ">>> [2/2] install_av1_phxaccel.sh"
sudo bash "$R/install_av1_phxaccel.sh" 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}

echo "================================================================"
if [ "$RC" -eq 0 ]; then
  echo "✅ Stage 50 完成。请重启一次，之后跑 30-verify。"
  echo "   验证 AV1：phx_av1 CLI / VTIsHardwareDecodeSupported('av01')"
else
  echo "❌ Stage 50 失败 rc=$RC，看日志。回滚：93-rollback-vcn.command"
fi
echo "日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
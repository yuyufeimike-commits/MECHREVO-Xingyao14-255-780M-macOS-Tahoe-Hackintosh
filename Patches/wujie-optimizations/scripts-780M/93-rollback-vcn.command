#!/bin/bash
# 93 · 回滚 Stage 50（VCN + AV1）
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/93-rollback-vcn-$(date +%Y%m%d-%H%M%S).log"
R="$DIR/../wujie14-mike/scripts/macos"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

echo ">>> install_vcn.sh --rollback" | tee -a "$LOG"
sudo bash "$R/install_vcn.sh" --rollback 2>&1 | tee -a "$LOG"
echo ">>> install_av1_phxaccel.sh --rollback" | tee -a "$LOG"
sudo bash "$R/install_av1_phxaccel.sh" --rollback 2>&1 | tee -a "$LOG"

echo "✅ VCN/AV1 已回滚（需重启）。日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
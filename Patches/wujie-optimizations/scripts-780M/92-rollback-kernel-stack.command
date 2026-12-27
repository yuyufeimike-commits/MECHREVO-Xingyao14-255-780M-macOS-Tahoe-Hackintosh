#!/bin/bash
# 92 · 回滚 Stage 40（内核栈）：恢复 PhxBringup/PhxAccel/PhxS0ix/PhxCPPC + 删 config 里的 PhxCPPC 条目
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/92-rollback-kernel-stack-$(date +%Y%m%d-%H%M%S).log"
R="$DIR/../wujie14-mike/scripts/macos"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

echo ">>> [1/2] rollback_kernel_hardening_b68_v21_4.sh" | tee -a "$LOG"
sudo bash "$R/rollback_kernel_hardening_b68_v21_4.sh" 2>&1 | tee -a "$LOG"
echo ">>> [2/2] 从 config.plist 移除 PhxCPPC 条目" | tee -a "$LOG"
sudo bash "$DIR/40b-config-add-cppc.sh" --remove 2>&1 | tee -a "$LOG"

echo "✅ 内核栈已回滚（需重启）。日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
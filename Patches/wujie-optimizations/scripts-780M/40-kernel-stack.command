#!/bin/bash
# 40 · Stage 3：内核栈升级（PhxBringup B68 + PhxAccel(w/ VCN) + PhxCPPC 1.0.3）
#   + 在 config.plist Kernel->Add 追加 PhxCPPC.kext 条目（PhxS0ix 不启用：本机无 LPS0/LXEN）
# 完成后必须重启。
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$DIR/logs"; mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/40-kernel-stack-$(date +%Y%m%d-%H%M%S).log"
R="$DIR/../wujie14-mike/scripts/macos"

echo "================================================================"
echo " Stage 40 · 内核栈（PhxBringup B68 / PhxAccel / PhxCPPC）"
echo " 日志: $LOG"
echo "================================================================"

sudo -v || { echo "✗ 密码未通过"; read -n 1 -s -r -p "按任意键关闭..."; exit 1; }

echo ">>> [1/2] install_kernel_hardening_b68_v21_4.sh"
sudo bash "$R/install_kernel_hardening_b68_v21_4.sh" 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}
if [ "$RC" -ne 0 ]; then
  echo "❌ 内核加固脚本失败 rc=$RC —— 不要重启前先看日志/回滚"
  echo "日志: $LOG"; read -n 1 -s -r -p "按任意键关闭..."; exit 1
fi

echo ">>> [2/2] 40b-config-add-cppc.sh（给 config.plist 加 PhxCPPC 条目）"
sudo bash "$DIR/40b-config-add-cppc.sh" 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}

echo "================================================================"
if [ "$RC" -eq 0 ]; then
  echo "✅ Stage 40 完成。请立即重启，然后跑 30-verify。"
else
  echo "❌ 配置追加失败 rc=$RC，看日志。"
fi
echo "日志: $LOG"
read -n 1 -s -r -p "按任意键关闭..."
echo
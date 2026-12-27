#!/bin/bash
# VCN 4.0.2 硬解 / 转码验证脚本（星耀14 255）
# 用法：
#   bash Patches/vcn-decode-only/verify-vcn.sh [可选: 4K AV1/HEVC 视频路径]
# 说明：
#   - 默认 decode 模式（/Library/GPUBundles/phxva-no-enc）：硬解走 VCN，编码自动回退软件；
#     本脚本会生成 H.264 源并做并发转码，验证不会卡死 VCN。
#   - 若当前是 full 模式（无 phxva-no-enc / phxva-off），脚本只做解码测试并跳过并发转码，
#     避免触发已知的硬解+硬编并发卡死。
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
T="$HERE/vt_test"
TMP="${TMPDIR:-/tmp}"
SRC="$TMP/vcn_verify_h264.mp4"
OUT="$TMP/vcn_verify_transcode.mp4"

if [ ! -x "$T" ]; then
  if command -v swiftc >/dev/null 2>&1; then
    echo "[INFO] 编译 vt_test..."
    swiftc -O -framework AVFoundation -framework VideoToolbox -framework CoreMedia -framework CoreVideo \
      "$HERE/vt_test.swift" -o "$T" || exit 1
  else
    echo "[FAIL] 缺少 vt_test 可执行文件，且没有 swiftc 可编译"; exit 1
  fi
fi

vcn_stat() { sysctl -n debug.phxvcn_stat 2>/dev/null || echo "(debug.phxvcn_stat 不可用)"; }
vcn_submits() { printf '%s\n' "$1" | sed -n 's/.*submits \([0-9][0-9]*\).*/\1/p' | head -1; }
vcn_stuck() { printf '%s\n' "$1" | sed -n 's/.*stuck \([0-9][0-9]*\).*/\1/p' | head -1; }
mmvm_stat() { sysctl -n debug.phxmmvm_stat 2>/dev/null || echo "(debug.phxmmvm_stat 不可用)"; }

MODE="full"
if [ -e /Library/GPUBundles/phxva-off ]; then MODE="off"
elif [ -e /Library/GPUBundles/phxva-no-enc ]; then MODE="decode"
fi

echo "=================================================="
echo " VCN 验证 · 当前模式：$MODE"
echo "=================================================="
if ! sysctl -n debug.phxvcn >/dev/null 2>&1; then
  echo "[FAIL] debug.phxvcn 不存在：PhxVADriver / PhxAccel 未加载"
  exit 1
fi
BEFORE="$(vcn_stat)"
echo "VCN 内核：$(sysctl -n debug.phxvcn 2>/dev/null)"
echo "提交前：$(printf '%s\n' "$BEFORE" | cut -c1-220)"
echo "MMHUB：$(mmvm_stat | cut -c1-160)"

if [ "$MODE" = "off" ]; then
  echo "[WARN] VCN 已暂停（ctl/vcn=off）；如需硬解请设置：echo decode > /Users/Shared/gpu/ctl/vcn"
  exit 0
fi

if [ $# -ge 1 ] && [ -f "$1" ]; then
  echo
  echo "---- 1) 视频解码测试：$1 ----"
  "$T" decode "$1" || { echo "[FAIL] 解码测试失败"; exit 1; }
else
  echo
  echo "[INFO] 未提供视频文件，跳过 4K 解码测试；可传入 4K AV1 视频路径验证硬解。"
fi

if [ "$MODE" = "full" ]; then
  echo
  echo "[WARN] 当前是 full 模式（硬解+硬编均启用）。为避免触发 VCN 并发卡死，跳过编码/转码测试。"
  echo "       如需完整验证，请先切到仅硬解模式（2 秒生效）："
  echo "         echo decode > /Users/Shared/gpu/ctl/vcn"
  echo "       等 /Library/GPUBundles/phxva-no-enc 出现后重跑本脚本。"
  AFTER="$(vcn_stat)"
  echo "提交后：$(printf '%s\n' "$AFTER" | cut -c1-220)"
  exit 0
fi

echo
echo "---- 2) H.264 软件回退编码测试（60 帧 1280x800）----"
"$T" encode "$SRC" 2 || { echo "[FAIL] 编码测试失败"; exit 1; }
ls -l "$SRC" 2>/dev/null || true

echo
echo "---- 3) 并发转码测试（硬解 + 软件编码，Photos 同场景）----"
"$T" transcode "$SRC" "$OUT" || { echo "[FAIL] 转码测试失败"; exit 1; }
ls -l "$OUT" 2>/dev/null || true
SZ="$(stat -f%z "$OUT" 2>/dev/null || echo 0)"

AFTER="$(vcn_stat)"
echo
echo "提交后：$(printf '%s\n' "$AFTER" | cut -c1-260)"
echo "MMHUB：$(mmvm_stat | cut -c1-160)"

B_SUB="$(vcn_submits "$BEFORE")"; A_SUB="$(vcn_submits "$AFTER")"
STUCK="$(vcn_stuck "$AFTER")"
echo
if [ "${STUCK:-0}" != "0" ]; then
  echo "[FAIL] VCN 已卡死（stuck=$STUCK）！请重启恢复硬解。"
  exit 1
fi
if [ "${SZ:-0}" -le 0 ]; then
  echo "[FAIL] 转码输出为空"
  exit 1
fi
if [ -n "$B_SUB" ] && [ -n "$A_SUB" ] && [ "$A_SUB" -le "$B_SUB" ]; then
  echo "[WARN] VCN submits 未增加（$B_SUB → $A_SUB）：硬解可能没有走 VCN"
  exit 1
fi
echo "[PASS] VCN 健康：stuck=0，转码输出 ${SZ} 字节，submits ${B_SUB:-?} → ${A_SUB:-?}"
echo "       提示：如果传入了视频，submits 增量包含解码帧；单独编码测试不应增加 submits。"

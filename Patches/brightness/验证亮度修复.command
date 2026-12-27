#!/bin/bash
# 屏幕亮度修复验证（重启后双击运行）
# 检查项：新 PhxAccel 是否加载、probe 参数是否发布、WindowServer 是否仍报 probe 失败、
#         控制中心滑块是否驱动硬件背光、F1/F2 亮度键是否生效
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
PASS=0; FAIL=0
ok(){ echo "  [OK]   $*"; PASS=$((PASS+1)); }
bad(){ echo "  [FAIL] $*"; FAIL=$((FAIL+1)); }
warn(){ echo "  [WARN] $*"; }

read_lin(){ ioreg -r -n AppleBacklightDisplay -l -w0 2>/dev/null | grep -o '"linear-brightness"={[^}]*}' | head -1 | sed -E 's/.*"value"=([0-9]+).*/\1/'; }
read_sets(){ ioreg -r -n backlight -l -w0 2>/dev/null | grep -oE '"PhxSets" = [0-9]+' | head -1 | grep -oE '[0-9]+$'; }
read_trace(){ ioreg -r -n PhxAMDFB -l -w0 2>/dev/null | grep -o '"PhxTrace" = "[^"]*"' | head -1; }

echo "=================================================="
echo "  黑苹果屏幕亮度修复验证 (PhxBacklight probe keys)"
echo "=================================================="
echo
echo "提示：开机后请先等 90~120 秒（/var/db/phxboot.pending 消失）再重启或睡眠，"
echo "      否则 phxboot 的安全回退会关闭 GPU 驱动（表现为掉驱动）。"
echo "      滑块拖到最底时面板会变黑（背光=0），按 F1/F2 或拖回即可，不是死机。"
echo
if [ -e /var/db/phxboot.pending ]; then
  echo "  [注意] /var/db/phxboot.pending 仍在：phxboot 保护期未结束，现在不要重启/睡眠。"
  echo
fi
echo "【1】驱动加载"
LOADED="$(kmutil showloaded 2>/dev/null)"
if echo "$LOADED" | grep -q 'com.luuumi.PhxAccel.*2C059388-6433-3A09-AB1A-DE6112E1391F'; then
  ok "PhxAccel 新版本已加载 (UUID 2C059388...)"
else
  bad "PhxAccel 仍是旧版本或未加载：$(echo "$LOADED" | grep -i PhxAccel | head -1)"
  echo "         请先重启电脑，再运行本脚本。"
fi
if echo "$LOADED" | grep -qi 'as.acidanthera.BrightnessKeys'; then
  ok "BrightnessKeys.kext 已加载"
else
  warn "BrightnessKeys.kext 未加载（F1/F2 亮度键可能无效；请确认 EFI 中已启用并重启）"
fi
echo
echo "【2】IODisplay 亮度 probe 参数（修复的核心）"
PARAMS="$(ioreg -r -n AppleBacklightDisplay -l -w0 2>/dev/null)"
for k in brightness-probe linear-brightness-probe; do
  if echo "$PARAMS" | grep -q "\"$k\""; then ok "$k 已发布"; else bad "$k 缺失（新 PhxAccel 未生效？）"; fi
done
echo "  当前 linear-brightness=$(read_lin)/1024  PhxSets=$(read_sets)"
echo
echo "【3】WindowServer 最近 2 分钟是否仍报 linear-brightness-probe 失败"
ERR=$(log show --last 2m --style compact --predicate 'process == "WindowServer"' 2>/dev/null | grep -c 'Set linear-brightness-probe')
if [ "${ERR:-0}" -eq 0 ]; then ok "无 'Set linear-brightness-probe failed' 报错"; else bad "仍有 $ERR 条 probe 失败日志"; fi
echo
echo "【4】控制中心滑块联动测试（12 秒）"
echo "  >>> 请现在拖动 右上角控制中心 的「显示器」亮度滑块（或 系统设置 > 显示器 里的亮度滑块）"
BEFORE_LIN=$(read_lin); BEFORE_SETS=$(read_sets)
FIRST="$BEFORE_LIN"; LAST="$BEFORE_LIN"; N=0; LIST=""
for i in $(seq 1 24); do
  v=$(read_lin)
  if [ -n "$v" ]; then
    case " $LIST " in *" $v "*) ;; *) LIST="$LIST $v"; N=$((N+1));; esac
    LAST="$v"
  fi
  sleep 0.5
done
AFTER_SETS=$(read_sets)
echo "  linear-brightness: 开始 $BEFORE_LIN -> 结束 $LAST ；采样到的不同值($N 个):$LIST"
echo "  PhxSets: $BEFORE_SETS -> $AFTER_SETS"
if [ "$N" -ge 2 ] || { [ -n "$BEFORE_SETS" ] && [ -n "$AFTER_SETS" ] && [ "$AFTER_SETS" != "$BEFORE_SETS" ]; }; then
  ok "控制中心滑块已驱动硬件背光"
else
  bad "滑块拖动期间硬件背光参数没有变化"
fi
echo "  最近驱动调用记录: $(read_trace | cut -c1-220)"
echo
echo "【5】键盘亮度键测试（10 秒，可选）"
echo "  >>> 请按 F1 / F2（或 Fn+F1 / Fn+F2）亮度键 3~5 次"
B=$(read_lin); L="$B"; N2=0; L2=""
for i in $(seq 1 20); do
  v=$(read_lin)
  if [ -n "$v" ]; then
    case " $L2 " in *" $v "*) ;; *) L2="$L2 $v"; N2=$((N2+1));; esac
    L="$v"
  fi
  sleep 0.5
done
echo "  linear-brightness: $B -> $L ；不同值($N2 个):$L2"
if [ "$N2" -ge 2 ]; then ok "F1/F2 亮度键生效"; else warn "未检测到 F1/F2 变化（可用 Fn+F1/F2 再试；若仍无效告诉我）"; fi
echo
echo "=================================================="
echo " 结果：OK=$PASS  FAIL=$FAIL"
if [ "$FAIL" -eq 0 ]; then echo " 亮度修复验证通过"; else echo " 仍有项目未通过，请把以上输出发给助手。"; fi
echo "=================================================="

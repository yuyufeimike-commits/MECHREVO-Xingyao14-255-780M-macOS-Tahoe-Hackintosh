#!/bin/bash
# 120Hz 深度验证：硬件 OTG0 帧计数 + 系统节拍 + 合成器翻页节奏 + 物理慢动作拍摄方法
# 需要管理员密码（读取 OTG0/DPCD 寄存器）；约 30 秒。只读，不改变任何显示状态。
if [ "$(id -u)" -ne 0 ]; then
  echo "需要管理员权限读取 OTG0/DPCD 寄存器，请输入开机密码："
  exec sudo /bin/bash "$0" "$@"
fi
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$HERE/Patches/120hz/tools/bin"
echo "=================================================="
echo " 120Hz 深度验证（只读）"
echo "=================================================="
echo
echo "【1】硬件真相：OTG0 帧计数 10 秒（GPU 实际驱动 eDP 链路送帧的速率）"
if [ -x "$BIN/otgrate" ]; then
  "$BIN/otgrate" 10
else
  echo "缺少 $BIN/otgrate"
fi
echo
echo "【2】系统看到的模式"
[ -x "$BIN/modeprobe" ] && "$BIN/modeprobe"
echo
echo "【3】CVDisplayLink 回调节拍（5 秒）"
[ -x "$BIN/vblrate" ] && "$BIN/vblrate"
echo
echo "【4】合成器连续动画 10 秒：实际翻页数 / 帧间隔分布"
if [ -x "$BIN/laprobe" ]; then
  snap() {
    for k in nvaccel_iop_ok nvaccel_iop_flips nvaccel_iop_gap1 nvaccel_iop_gap2 nvaccel_iop_gap3 nvaccel_iop_gap4 \
             nvaccel_iop_async_drop nvaccel_iop_late nvaccel_iop_fail phxfb_vbl_n; do
      printf "%s=%s\n" "$k" "$(sysctl -n debug.$k 2>/dev/null)"
    done
  }
  snap > /tmp/.phx_s0.$$; T0=$(date +%s.%N 2>/dev/null || date +%s)
  "$BIN/laprobe" 10
  T1=$(date +%s.%N 2>/dev/null || date +%s)
  snap > /tmp/.phx_s1.$$
  python3 - "$T0" "$T1" /tmp/.phx_s0.$$ /tmp/.phx_s1.$$ <<'PY'
import sys
t0,t1=float(sys.argv[1]),float(sys.argv[2]); dt=max(t1-t0,0.1)
d0=dict(x.split('=') for x in open(sys.argv[3]).read().split())
d1=dict(x.split('=') for x in open(sys.argv[4]).read().split())
def delta(k):
    try: return int(d1.get(k,0))-int(d0.get(k,0))
    except: return 0
flips=delta('nvaccel_iop_flips'); ok=delta('nvaccel_iop_ok')
g1,g2,g3,g4=[delta('nvaccel_iop_gap%d'%i) for i in (1,2,3,4)]
vbl=delta('phxfb_vbl_n')
print(f"  实际翻页: flips=+{flips} ({flips/dt:.1f}/s), iop_ok=+{ok}")
print(f"  帧间隔: 1帧=+{g1}  2帧=+{g2}  3帧=+{g3}  >=4帧/空闲=+{g4}  → 单刷新周期占比 {100.0*g1/max(flips,1):.1f}%")
print(f"  丢弃/失败: async_drop=+{delta('nvaccel_iop_async_drop')} late=+{delta('nvaccel_iop_late')} fail=+{delta('nvaccel_iop_fail')}")
print(f"  VBL 定时器: +{vbl} ({vbl/dt:.1f}/s)")
okflag = flips/dt > 110 and g1 >= flips*0.85 and delta('nvaccel_iop_fail')==0
print("  判定:", "PASS - 面板以 ~120 帧/秒接收新画面" if okflag else "CHECK - 翻页率或节奏未达 120Hz 预期")
PY
  rm -f /tmp/.phx_s0.$$ /tmp/.phx_s1.$$
else
  echo "缺少 $BIN/laprobe"
fi
echo
echo "【5】物理/光学验证（最可靠，不依赖任何系统计数）"
cat <<EOF
  1. 用 iPhone 打开「慢动作」(240fps)，对准屏幕。
  2. 在另一个终端运行全屏黑白逐帧频闪（每个颜色恰好持续一个刷新周期）：
       "$BIN/strobe" 15
     （按 Esc 或点击屏幕可提前退出）
  3. 回放慢动作，数一次白色持续了几个相机帧：
       - 2 个慢动作帧 ≈ 8.33ms → 120Hz
       - 4 个慢动作帧 ≈ 16.67ms → 60Hz
  原理：iPhone 240fps 每个相机帧 4.17ms，120Hz 的一次刷新只有 8.33ms，必然只占约 2 个相机帧。
EOF
echo
read -n 1 -s -r -p "按任意键关闭..."
echo

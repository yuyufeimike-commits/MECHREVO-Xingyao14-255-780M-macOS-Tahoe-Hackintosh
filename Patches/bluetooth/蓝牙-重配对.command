#!/bin/bash
# 蓝牙 AirPods 重配对向导（根因：Mac 里存的 link key 与 AirPods 不匹配 → 705 认证失败）
# 用法：双击运行，按屏幕提示做 3 步，最后自动抓 45 秒日志并判读结果。
# 输出: ~/Desktop/780M-优化/logs/bt-repair-<时间>.log

DIR="$HOME/Desktop/780M-优化"
LOG="$DIR/logs/bt-repair-$(date +%Y%m%d-%H%M%S).log"
mkdir -p "$DIR/logs"

echo "================================================================"
echo " 蓝牙重配对向导  $(date '+%H:%M:%S')"
echo "---------------------------------------------------------------"
echo " 上次日志结论: Found link key → 认证失败 STATUS 705"
echo "               (BT_ERROR_AUTHENTICATION_FAILURE) → 旧密钥已失效"
echo "================================================================"
echo
echo "【第 1 步】在马上打开的「蓝牙」设置里，找到 AirPods（可能叫 AirPods #12）："
echo "          点它右边的 ⓘ 按钮 → 点「忽略此设备 / Forget This Device」并确认。"
echo "          (如果列表里有好几个 AirPods 条目，每个都忽略掉)"
echo
echo "【第 2 步】把两只 AirPods 放回充电盒、开盖，轻点两下盒子正面的触控区，"
echo "          直到指示灯闪白光（进入配对模式）。若灯不闪：盖上盖等 15 秒再开盖重试。"
echo
echo "【第 3 步】等 AirPods 重新出现在 Mac 蓝牙列表里，点「连接」。"
echo

open "x-apple.systempreferences:com.apple.preference.bluetooth" 2>/dev/null || \
  open "/System/Library/PreferencePanes/Bluetooth.prefPane" 2>/dev/null

echo "---------------------------------------------------------------"
read -r -p "做完第 1、2 步后按回车开始录制，然后立刻去点「连接」(45 秒内)。"
echo "开始录制 45 秒，请现在点连接..."

SUDO=""
if ! sudo -n true 2>/dev/null; then
  echo "需要蓝牙系统日志权限，请输入开机密码（回车则只录普通日志）:"
  sudo -v || SUDO=""
fi

$SUDO log stream --style compact --predicate '(process == "bluetoothd") OR (process == "bluetoothaudiod") OR (process == "coreaudiod") OR (subsystem CONTAINS[c] "bluetooth") OR (eventMessage CONTAINS[c] "AirPods") OR (eventMessage CONTAINS[c] "BTAC")' > "$LOG" 2>&1 &
PID=$!
for i in $(seq 1 45); do
  sleep 1
  printf "\r剩余 %2d 秒 " $((45 - i))
done
echo
$SUDO kill $PID 2>/dev/null
wait $PID 2>/dev/null

echo
echo "==================== 日志判读 ===================="
if grep -qE "BT_ERROR_AUTHENTICATION_FAILURE|STATUS 705|NO_KEYS_FOR_PEER" "$LOG"; then
  echo "结果: 还是认证失败(705) —— 旧密钥还在，说明第 1 步没忽略干净，或 AirPods 没进配对模式(没闪白光)。"
elif grep -qiE "A2DP.*(Stream|Started|Connected)|Audio.*Stream|AVDTP.*(Open|Start)" "$LOG"; then
  echo "结果: 出现 A2DP/音频流连接成功迹象，应该是连上了。"
else
  echo "结果: 本次日志没有明显失败也没有明确成功，请看下面摘要。"
fi
echo "---- 关键行 ----"
grep -nE "AUTHENTICATION_FAILURE|STATUS 705|NO_KEYS_FOR_PEER|Connection Complete|ConnectDevice completed|A2DP|AVDTP|Link key|link key" "$LOG" | grep -v "WiFi" | tail -25 | cut -c1-260
echo "日志文件: $LOG ($(wc -l < "$LOG" | tr -d ' ') 行)"
echo "把终端里的判读结果告诉我，或者直接说「抓完了」，我来读日志。"
sleep 5

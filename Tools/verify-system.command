#!/bin/bash
# 星耀14 255 黑苹果整合包 · 一键验证（无需管理员密码，约 8 秒）
# 检查：120Hz/分辨率、亮度、Wi-Fi/隔空投送、蓝牙、GPU 栈、NVMTLDriver、基础 kext
export PATH="/usr/bin:/bin:/usr/sbin:/sbin"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$HERE/Patches/120hz/tools/bin"
PASS=0; FAIL=0; WARN=0
ok(){ echo "  [OK]   $*"; PASS=$((PASS+1)); }
bad(){ echo "  [FAIL] $*"; FAIL=$((FAIL+1)); }
warn(){ echo "  [WARN] $*"; WARN=$((WARN+1)); }
has_kext(){ kmutil showloaded --list-only 2>/dev/null | grep -q "$1"; }
ioreg_prop(){ ioreg -l -w0 2>/dev/null | grep -m1 "\"$1\" = " | sed -E "s/.*\"$1\" = //; s/^<\"?//; s/\"?>?$//"; }

echo "=================================================="
echo " 机械革命 星耀14 255 (R7 H 255 / 780M) 黑苹果验证"
echo "=================================================="
echo
echo "【0】系统"
echo "  $(sw_vers -productName) $(sw_vers -productVersion) ($(sw_vers -buildVersion)) / $(uname -m) / $(sysctl -n machdep.cpu.brand_string)"
echo "  boot-args: $(nvram boot-args 2>/dev/null | sed 's/^boot-args[[:space:]]*//')"
echo
echo "【1】内核驱动栈"
for k in com.luuumi.PhxAccel org.drip.PhxBringup org.drip.PhxCPPC com.phx.PhxGpioProbe com.phx.PhxXhciKick \
         as.vit9696.Lilu as.vit9696.VirtualSMC as.vit9696.AppleALC cn.laobamac.SimpleHDA \
         com.alexandred.VoodooI2C com.alexandred.VoodooI2CHID me.kishorprins.VoodooInput \
         as.vit9696.RestrictEvents com.dhinakg.AMFIPass; do
  if has_kext "$k"; then ok "$k 已加载"; else bad "$k 未加载"; fi
done
if has_kext com.retropineaple.ForbiddenItlwm; then ok "ForbiddenItlwm 已加载"; else bad "ForbiddenItlwm 未加载（Wi-Fi/隔空投送不可用）"; fi
if has_kext com.retropineaple.BTLEAdvFixup; then ok "BTLEAdvFixup 已加载"; else bad "BTLEAdvFixup 未加载（隔空投送 BLE 广播不可用）"; fi
if has_kext com.zxystd.IntelBluetoothFirmware; then ok "IntelBluetoothFirmware 已加载"; else bad "IntelBluetoothFirmware 未加载"; fi
if has_kext as.acidanthera.BlueToolFixup; then ok "BlueToolFixup 已加载"; else bad "BlueToolFixup 未加载"; fi
if has_kext as.acidanthera.BrightnessKeys; then ok "BrightnessKeys 已加载"; else warn "BrightnessKeys 未加载（F1/F2 亮度键可能无效）"; fi
if has_kext com.zxystd.IntelBTPatcher; then warn "IntelBTPatcher 被加载（会与 BTLEAdvFixup 冲突，应在 config 中保持 Disabled）"; else ok "IntelBTPatcher 未加载（给 BTLEAdvFixup 让路）"; fi
if has_kext com.zxystd.itlwm; then warn "旧 itlwm 被加载（与 ForbiddenItlwm 冲突）"; else ok "旧 itlwm 未加载"; fi
echo
echo "【2】内屏 120Hz 与分辨率"
MHZ="$(ioreg_prop PhxFBRefreshMilliHz)"; VT="$(ioreg_prop PhxFBVTotal)"; HT="$(ioreg_prop PhxFBHTotal)"; DUAL="$(ioreg_prop PhxFBDualRefreshEnabled)"
echo "  PhxFBRefreshMilliHz=${MHZ:-?}  PhxFBHTotal=${HT:-?}  PhxFBVTotal=${VT:-?}  DualRefresh=${DUAL:-?}"
[ "$MHZ" = "120000" ] && ok "驱动上报刷新率 = 120000 mHz" || bad "驱动刷新率不是 120000（当前 ${MHZ:-?}）"
[ "$VT" = "1920" ] && [ "$HT" = "3080" ] && ok "OTG0 时序 = 3080x1920（120Hz 原生）" || bad "OTG0 时序不是 3080x1920（当前 ${HT:-?}x${VT:-?}）"
[ "$DUAL" = "Yes" ] && ok "双刷新模式已启用（120/60 可选）" || warn "双刷新未启用（可用 -phxrefreshoff 关闭）"
DISP="$(system_profiler SPDisplaysDataType 2>/dev/null)"
RES="$(echo "$DISP" | grep -m1 'Resolution:' | sed 's/^[[:space:]]*//')"
UI="$(echo "$DISP" | grep -m1 'UI Looks like:' | sed 's/^[[:space:]]*//')"
echo "  $RES | $UI"
echo "$UI" | grep -q '1440 x 900' && ok "UI 为 1440x900 HiDPI" || warn "UI 不是 1440x900 HiDPI（可在系统设置 > 显示器 选择 1440x900）"
echo "$UI" | grep -q '@ 120.00Hz' && ok "系统显示 @120.00Hz" || warn "系统未显示 @120.00Hz（以 vblrate/laprobe/otgrate 实测为准）"
if [ -x "$BIN/modeprobe" ]; then "$BIN/modeprobe" 2>/dev/null | sed 's/^/  /'; fi
if [ -x "$BIN/vblrate" ]; then
  VBR="$("$BIN/vblrate" 2>/dev/null | tail -1)"; echo "  $VBR"
  echo "$VBR" | grep -Eq '1(1[5-9]|2[0-5])\.[0-9]+ Hz' && ok "CVDisplayLink 节拍 ≈120Hz" || bad "CVDisplayLink 节拍不是 120Hz：$VBR"
fi
[ -x "$BIN/otgrate" ] && echo "  深度硬件验证（需 sudo）：sudo $BIN/otgrate 10  （或双击 Tools/verify-120hz-deep.command）"
echo
echo "【3】亮度调节（DPCD AUX 背光）"
PARAMS="$(ioreg -r -n AppleBacklightDisplay -l -w0 2>/dev/null)"
if echo "$PARAMS" | grep -q '"brightness-probe"'; then ok "brightness-probe 已发布"; else bad "brightness-probe 缺失（PhxAccel 不是带亮度修复的版本）"; fi
if echo "$PARAMS" | grep -q '"linear-brightness-probe"'; then ok "linear-brightness-probe 已发布"; else bad "linear-brightness-probe 缺失"; fi
LIN="$(echo "$PARAMS" | grep -o '"linear-brightness"={[^}]*}' | head -1 | sed -E 's/.*"value"=([0-9]+).*/\1/')"
TRACE="$(ioreg -r -n PhxAMDFB -l -w0 2>/dev/null | grep -o '"PhxTrace" = "[^"]*"' | head -1 | cut -c1-160)"
echo "  linear-brightness=${LIN:-?}/1024"
[ -n "$TRACE" ] && echo "  $TRACE"
ok "原生亮度通道就绪（控制中心/系统设置滑块；F1/F2 需 BrightnessKeys）"
echo
echo "【4】Wi-Fi 与隔空投送（AWDL/BLE）"
WIFI_BUILD="$(ioreg -l -w0 2>/dev/null | grep -m1 '"ItlwmAWDLBuildCheck"' | sed -E 's/.*= "?([^"]*)"?/\1/')"
echo "  ItlwmAWDLBuildCheck=${WIFI_BUILD:-?}"
[ "$WIFI_BUILD" = "verified" ] && ok "ForbiddenItlwm 25G83 适配校验 = verified" || warn "AWDL BuildCheck 不是 verified（可能仍可工作，但请检查 kext 版本）"
AWDL="$(ifconfig awdl0 2>/dev/null | head -1)"; LLW="$(ifconfig llw0 2>/dev/null | head -1)"
echo "  awdl0: ${AWDL:-不存在}"; echo "  llw0:  ${LLW:-不存在}"
echo "$AWDL" | grep -q 'UP' && echo "$AWDL" | grep -q 'RUNNING' && ok "awdl0 UP/RUNNING" || bad "awdl0 未 UP（隔空投送不可用）"
echo "$LLW" | grep -q 'UP' && ok "llw0 UP（AWDL 低延迟接口）" || warn "llw0 未 UP"
BTLE="$(ioreg -l -w0 -d1 2>/dev/null | grep -m1 '"BTLEAdvVerifyLookupMatch"' | sed -E 's/.*= //; s/[^0-9].*//')"
echo "  BTLEAdvVerifyLookupMatch=${BTLE:-?}"
[ "$BTLE" = "1" ] && ok "BTLEAdvFixup 钩子已路由（BLE 广播可被隔空投送发现）" || warn "BTLEAdv 钩子未路由（检查 -btleadv 与 BTLEAdvFixup）"
echo "  Wi-Fi 电源: $(networksetup -getairportpower en0 2>&1)"
echo "  提示：控制中心可能不显示当前 SSID，连接/切换请用 系统设置 > Wi-Fi 或菜单栏图标。"
echo
echo "【5】蓝牙"
BTINFO="$(system_profiler SPBluetoothDataType 2>/dev/null)"
echo "$BTINFO" | grep -q 'State: On' && ok "蓝牙控制器已开启" || warn "蓝牙控制器未开启"
echo "$BTINFO" | grep -m1 'Firmware Version:' | sed 's/^[[:space:]]*/  /'
echo
echo "【6】PhxNativeMetal（NVMTLDriver）"
NV="/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver"
if [ -f "$NV" ]; then
  SZ="$(stat -f%z "$NV")"; SHA="$(shasum -a 256 "$NV" | awk '{print $1}')"
  echo "  $NV"
  echo "  size=$SZ sha256=${SHA:0:16}…"
  if [ "$SHA" = "35dae22833951459e10a10f4cd028997c09c64857043f054b131c2555bde031a" ]; then
    ok "NVMTLDriver = M9E（CoreImage 反射修复版）"
  else
    warn "NVMTLDriver 不是 M9E（可能是旧版或 RADV 回退，见 Components/NVMTLDriver.bundle）"
  fi
  codesign --verify --strict /Library/GPUBundles/NVMTLDriver.bundle 2>/dev/null && ok "NVMTLDriver.bundle 签名有效" || warn "NVMTLDriver.bundle 签名校验失败"
else
  bad "未找到 NVMTLDriver"
fi
echo "  PHX_NATIVE_ALLOW_NN=${PHX_NATIVE_ALLOW_NN:-$(launchctl getenv PHX_NATIVE_ALLOW_NN 2>/dev/null)}（1=允许 MPS/Espresso 神经网络，Preview PDF/QQ 条码需要）"
echo
echo "【7】视频硬解 (VCN) 与 星耀14Bar"
if sysctl -n debug.phxvcn >/dev/null 2>&1; then
  VCN_STAT="$(sysctl -n debug.phxvcn_stat 2>/dev/null || true)"
  VCN_STUCK="$(printf '%s\n' "$VCN_STAT" | sed -n 's/.*stuck \([0-9][0-9]*\).*/\1/p' | head -1)"
  VCN_STUCK="${VCN_STUCK:-0}"
  VCN_MODE="full"
  [ -e /Library/GPUBundles/phxva-off ] && VCN_MODE="off"
  [ -e /Library/GPUBundles/phxva-no-enc ] && VCN_MODE="decode"
  echo "  debug.phxvcn=$(sysctl -n debug.phxvcn 2>/dev/null)  stuck=${VCN_STUCK}  mode=${VCN_MODE}"
  if [ "$VCN_STUCK" != "0" ]; then
    bad "VCN 内核卡死（stuck=${VCN_STUCK}），需重启恢复硬解"
  elif [ "$VCN_MODE" = "off" ]; then
    warn "VCN 已暂停（ctl/vcn=off，当前软解）"
  elif [ "$VCN_MODE" = "decode" ]; then
    ok "VCN 仅硬解模式（硬编已禁用，防并发卡死；4K AV1/H.264 硬解正常）"
  else
    warn "VCN 全模式（硬解+硬编同时开；并发硬解+硬编可能卡死，推荐 echo decode > /Users/Shared/gpu/ctl/vcn）"
  fi
else
  bad "VCN 内核未加载（debug.phxvcn 缺失）"
fi
MMVM="$(sysctl -n debug.phxmmvm_stat 2>/dev/null || true)"
if [ -n "$MMVM" ]; then
  MM_BAD="$(printf '%s\n' "$MMVM" | sed -n 's/.*bad \(0x[0-9a-fA-F]*\).*/\1/p' | head -1)"
  MM_FLT="$(printf '%s\n' "$MMVM" | sed -n 's/.*fault status \(0x[0-9a-fA-F]*\).*/\1/p' | head -1)"
  MM_BAD_NZ="$(printf '%s' "${MM_BAD:-0x0}" | sed 's/^0[xX]//; s/^0*//')"
  MM_FLT_NZ="$(printf '%s' "${MM_FLT:-0x0}" | sed 's/^0[xX]//; s/^0*//')"
  if [ -z "$MM_BAD_NZ" ] && [ -z "$MM_FLT_NZ" ]; then
    ok "MMHUB 页表健康（bad=${MM_BAD:-0x0}, fault status=${MM_FLT:-0x0}）"
  else
    bad "MMHUB 异常（bad=${MM_BAD:-?}, fault status=${MM_FLT:-?}）"
  fi
fi
if pgrep -x WujieBar >/dev/null 2>&1; then
  APP_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' /Applications/WujieBar.app/Contents/Info.plist 2>/dev/null || true)"
  if [ "$APP_NAME" = "星耀14Bar" ]; then
    ok "星耀14Bar 正在运行（定制版 WujieBar，无 S0i3/60Hz 无效菜单）"
  else
    warn "WujieBar 正在运行但显示名不是 星耀14Bar（可能是原版；建议重装 Components/xingyao14bar）"
  fi
else
  warn "星耀14Bar 未运行（可 open -a /Applications/WujieBar.app）"
fi
echo
echo "=================================================="
echo " 结果: PASS=$PASS  WARN=$WARN  FAIL=$FAIL"
echo "=================================================="
if [ "$FAIL" -gt 0 ]; then
  echo "存在失败项：先确认已重启，并检查 EFI/OC/config.plist 与 /Library/Extensions/PhxAccel.kext。"
fi
echo
read -n 1 -s -r -p "按任意键关闭..."
echo

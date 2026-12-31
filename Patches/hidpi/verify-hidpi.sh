#!/bin/bash
# 只读验证 HiDPI / 300x190mm / 分辨率修复
set -uo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin

echo "== 1) 当前显示模式（应为 UI 1440x900 @ 120Hz，像素 2880x1800）"
system_profiler SPDisplaysDataType 2>/dev/null | grep -E "Resolution|UI Looks like|Retina|Main Display" | head -8

echo "== 2) PhxAccel 版本 & 300x190mm 代码"
dwarfdump --uuid /Library/Extensions/PhxAccel.kext/Contents/MacOS/PhxAccel 2>/dev/null | head -1
strings -a /Library/Extensions/PhxAccel.kext/Contents/MacOS/PhxAccel 2>/dev/null | grep -q PhxFBPanelDimsMM \
  && echo "PhxFBPanelDimsMM present" || echo "PhxFBPanelDimsMM MISSING"

echo "== 3) 开机 PhxFB 日志（dims=300x190mm / 快速 refresh 测量）"
/usr/bin/log show --last boot --style compact --predicate 'eventMessage CONTAINS "PhxFB: modes" OR eventMessage CONTAINS "PhxFB: refresh"' 2>/dev/null | cut -c1-190 | tail -4

echo "== 4) DisplayProductID-717 覆盖"
OVR=/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-756e6b6e/DisplayProductID-717
if [ -f "$OVR" ]; then
  plutil -lint "$OVR"
  /usr/bin/python3 - "$OVR" <<'PY'
import plistlib, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
print("  size(mm):", d.get("DisplayHorizontalImageSize"), "x", d.get("DisplayVerticalImageSize"),
      "ppmm:", d.get("target-default-ppmm"), "IOGFlags:", d.get("IOGFlags"))
PY
else
  echo "  MISSING $OVR"
fi

echo "== 5) EFI UIScale（只读：不挂载，读 nvram 与已挂载 ESP 若存在）"
nvram -p 2>/dev/null | grep -i "UIScale" | head -2 || true
for m in /Volumes/ESP-MAC /Volumes/ESP_MAC; do
  if [ -f "$m/EFI/OC/config.plist" ]; then
    plutil -extract UEFI.Output.UIScale raw "$m/EFI/OC/config.plist" 2>/dev/null | sed "s/^/  $m UIScale=/"
  fi
done

echo "== 6) 零拷贝 / 内核稳定"
sysctl debug.phxfb_zerocopy debug.phxfb_zc_flips debug.phx_hang_stat 2>/dev/null | cut -c1-120

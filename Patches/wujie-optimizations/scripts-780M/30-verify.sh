#!/bin/bash
# 30-verify.sh — 打印 Tier1/Tier2 生效状态（只读）。由 30-verify.command 用 sudo 调用。
set -u

echo "================================================================"
echo " 30 · 状态验证 $(date '+%F %T') "
echo "================================================================"

echo "== 系统 =="
sw_vers
echo
echo "== 启动 =="
sysctl -n kern.boottime
uptime
echo
echo "== NVRAM =="
nvram phxfb-boot 2>&1
nvram boot-args 2>&1
nvram 4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102:revpatch 2>&1
nvram 4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102:revcpu 2>&1
echo
echo "== sysctl debug.* =="
for k in debug.nvaccelfb debug.nvaccel_iop_ok debug.nvaccel_iop; do
  printf "%-22s = " "$k"; sysctl -n "$k" 2>/dev/null || echo "(无)"
done
echo
echo "== GPU =="
system_profiler SPDisplaysDataType 2>/dev/null | grep -E "Chipset|VRAM|Metal|Resolution" | sed 's/^ *//'
echo
echo "== PhxGPU 用户态 =="
NV=/System/Library/CoreServices/CoreTypes.bundle/Contents/Library/PhxGPU/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver
RADV=/System/Library/CoreServices/CoreTypes.bundle/Contents/Library/PhxGPU/nvmtl/libvulkan_radeon.dylib
ls -l "$NV" "$RADV" 2>&1
echo "--- NVMTLDriver 补丁标记 (0=无) ---"
for m in "vk: barrier fix: promoted" "fc dce: pruned" "integrated UMA default OFF" "G13 surface-in async" "pso cache: HIT" "phx-av1: AV1 HW decoder"; do
  c="$(strings -a "$NV" 2>/dev/null | grep -c "$m")"
  printf "   %-32s %s\n" "$m" "$c"
done
echo "--- RADV flat-namespace 计数 (0 = 已剥离) ---"
dyld_info -fixups "$RADV" 2>/dev/null | grep -c "flat-namespace"
echo "--- codesign ---"
codesign --verify --strict /System/Library/CoreServices/CoreTypes.bundle/Contents/Library/PhxGPU/NVMTLDriver.bundle 2>&1 && echo "NVMTLDriver: OK" || echo "NVMTLDriver: FAIL"
codesign --verify --strict "$RADV" 2>&1 && echo "RADV: OK" || echo "RADV: FAIL"
echo
echo "== RADV dlopen 耗时 =="
python3 -c "import ctypes,time; t=time.perf_counter(); ctypes.CDLL('$RADV'); print('%.2f ms' % ((time.perf_counter()-t)*1000))" 2>&1
echo
echo "== ESP config (revpatch 相关) =="
if ! diskutil info disk0s5 2>/dev/null | grep -q "Mounted:.*Yes"; then
  diskutil mount disk0s5 >/dev/null 2>&1 || true
fi
MNT="$(diskutil info disk0s5 2>/dev/null | awk -F: '/Mount Point:/{sub(/^[ \t]+/,"",$2); print $2}')"
if [ -n "${MNT:-}" ] && [ -f "$MNT/EFI/OC/config.plist" ]; then
  plutil -p "$MNT/EFI/OC/config.plist" 2>/dev/null | grep -E '"(revcpu|revpatch|revcpuname)"|boot-args'
else
  echo "(ESP 未挂载或读不到 config)"
fi
echo
echo "== phxboot.log 末尾 =="
tail -12 /var/log/phxboot.log 2>/dev/null
echo
echo "== WindowServer 诊断报告计数 =="
ls /Library/Logs/DiagnosticReports 2>/dev/null | grep -c -E "^WindowServer"

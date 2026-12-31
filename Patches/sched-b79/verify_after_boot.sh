#!/bin/bash
# =============================================================================
# v1.3 · 重启后验证脚本（只读；不需要 root）
#   用法: bash verify_after_boot.sh [输出文件]
# =============================================================================
OUT="${1:-/tmp/verify-after-boot.log}"
{
echo "=== date / uptime ==="; date; uptime; sysctl -n kern.boottime
echo "=== loaded phx kexts ==="; kmutil showloaded --list-only 2>&1 | grep -i -E "phx|sleep|cppc"
echo "=== NVMTL UUID (期望 B0357A13-… = v62) ==="; dwarfdump --uuid /Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver | head -1
echo "=== key sysctls ==="
for s in debug.phxs0ix_ready debug.phxs0ix_clpc debug.phxs0ix_choose_cpu debug.phxs0ix_choose_pack debug.phxs0ix_clpc_down_hold_us debug.phxs0ix_clpc_stat debug.phx_irq_fence debug.phx_irq_stat debug.phx_irq_fallback_us debug.phx_pm_mode debug.phx_pm_gfx_max debug.phx_pm_socket_mw_avg debug.phxfb_zerocopy debug.phxfb_zc_faults debug.phxfb_zc_flips debug.phx_hang_stat debug.phx_cppc_epp debug.phx_cppc_boost; do
  printf "%s: " "$s"; sysctl -n "$s" 2>&1 | head -1
done
echo "=== ctl / flags ==="
for f in /Users/Shared/gpu/ctl/*; do printf "%s=" "$(basename "$f")"; head -c 120 "$f" 2>/dev/null; echo; done
ls -la /Users/Shared/gpu/zerocopy-off /Users/Shared/gpu/gfxoff-off /Users/Shared/gpu/phx-native-windowserver 2>&1 || true
echo "=== daemon-state ==="; cat /Users/Shared/gpu/daemon-state 2>&1; echo
echo "=== WindowServer CA issues since boot ==="
L1=$(/usr/bin/log show --last boot --style compact --predicate 'process == "WindowServer" AND eventMessage CONTAINS "synchronize timed out"' 2>/dev/null | grep -c "synchronize timed out" || true)
L2=$(/usr/bin/log show --last boot --style compact --predicate 'process == "WindowServer" AND eventMessage CONTAINS "timed out fence"' 2>/dev/null | grep -c "timed out fence" || true)
L3=$(/usr/bin/log show --last boot --style compact --predicate 'process == "WindowServer" AND eventMessage CONTAINS "callback delayed"' 2>/dev/null | grep -c "callback delayed" || true)
echo "synchronize_timed_out=$L1 timed_out_fence=$L2 callback_delayed=$L3"
/usr/bin/log show --last boot --style compact --predicate 'process == "WindowServer" AND (eventMessage CONTAINS "synchronize timed out" OR eventMessage CONTAINS "timed out fence" OR eventMessage CONTAINS "callback delayed" OR eventMessage CONTAINS "Reconfiguration")' 2>&1 | cut -c1-190 | head -30
echo "=== lock / unlock milestones since boot ==="
/usr/bin/log show --last boot --style compact --predicate 'process == "loginwindow" AND (eventMessage CONTAINS "lockScreenImmediateUsingShortTimeout:] | enter" OR eventMessage CONTAINS "showScreenLock:] | enter" OR eventMessage CONTAINS "animationDidStop" OR eventMessage CONTAINS "authSuccess" OR eventMessage CONTAINS "loginIsComplete")' 2>&1 | cut -c1-170 | head -20
echo "=== PhxFB modes / refresh ==="
/usr/bin/log show --last boot --style compact --predicate 'eventMessage CONTAINS "PhxFB: modes" OR eventMessage CONTAINS "PhxFB: refresh"' 2>&1 | cut -c1-190 | head -6
echo "=== done ==="
} > "$OUT" 2>&1
echo "written: $OUT"

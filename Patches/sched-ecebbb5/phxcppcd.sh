#!/bin/bash
# local.phxcppcd: lightweight root power-control daemon for WUJIE 14 (PhxCPPC + PhxBringup + WujieBar).
# Watches /Users/Shared/gpu/ctl/ (world-writable so WujieBar.app toggles modes with zero password prompts):
#   ctl/cppc-mode  : "auto" (AC=128, Battery=192) | "epp <0-255>"
#   ctl/clpc       : "auto" (Apple-XCPM balanced) | "sprint" (fast burst) | "eco" (ultra-low Batt) | "1" (telemetry) | "0" (off)
#   ctl/choose-cpu : "auto"/"2" (PhxS0ix v22.1+ preferred-core + SMT steering) | "1" (telemetry dry-run) | "0" (off)
#   ctl/ecore      : "auto"/"2" (PhxS0ix v22.7 6P+2E Virtual E-Core @ cap=108) | "1" (7P+1E) | "2-eco" (6P+2E @ cap=84) | "0" (off)
#   ctl/cppc-boost : "1" (boost on) | "0" (boost off)
#   ctl/gfxoff     : "1" (CG+GFXOFF on, clears gfxoff-off) | "0" (off, touches gfxoff-off)
#   ctl/gpu-cap    : "auto" (AC=0, Batt=1200) | "race" (B77 mode=3 idle=1200/burst=2700 + 40ms GFXOFF) | "eco" (mode=2, max=1200) | "silent" (mode=1, max=800) | "max" (mode=0, max=2700)
#   ctl/zerocopy   : "1" (DCN 3.1.4 VMID15 zero-copy ON, clears zerocopy-off) | "0" (SSE fallback, touches zerocopy-off)
#   ctl/drr        : "1" (DCN 3.1.4 eDP HW ProMotion DRR 48<->120Hz ON) | "0" (default safe OFF)
#   ctl/drr-hz     : "0" (auto 48<->120Hz) | "48".."120" (explicit HW OTG0 Hz lock)
#   ctl/surf-sync  : "1" (default: debug.nvaccel_surface_gpu_on=0, prevents scroll/hover ghosting) | "0" (upstream async=1)
#   ctl/vcn        : "full" (HW decode+encode) | "decode" (HW decode only, phxva-no-enc) | "off" (disable PhxVADriver, phxva-off)
#   ctl/rsmu-auto  : "1"/"auto" (default: sync AC 54W/0x11 <-> Battery 28W/0x12 on hotplug/wake) | "ac" | "dc" | "0" (off)
#   ctl/power-tier : "off" (default) | integer 6..15 (W) — free-form software power wall (STAPM/SlowPPT/FastPPT derived continuously, applied last after profile/0x11)
# Backwards compatible with /Users/Shared/gpu/cppc-mode, cppc-off, zerocopy-off, and surf-async-on.
set -u

G="/Users/Shared/gpu"
CTL="${G}/ctl"
RUN_DIR="${G}/.run"
OFF="${G}/cppc-off"
STATUS_FILE="${G}/cppc-status"
STATE_FILE="${G}/daemon-state"
FLIGHT_LOG="${G}/hang-flight-recorder.log"
AC_EPP=128
BATT_EPP=208

mkdir -p "$CTL" "$RUN_DIR"
chmod 755 "$RUN_DIR" 2>/dev/null || true
# Restrict ctl/ to the desktop user (not world-writable 0777) so unprivileged/sandboxed accounts cannot inject toggles.
CTL_OWNER="$(stat -f '%Su' /dev/console 2>/dev/null || true)"
[[ -z "$CTL_OWNER" || "$CTL_OWNER" == "root" ]] && CTL_OWNER="$(id -un 501 2>/dev/null || echo root)"
if id "$CTL_OWNER" >/dev/null 2>&1; then
  chown "${CTL_OWNER}:staff" "$CTL" 2>/dev/null || true
  chmod 750 "$CTL" 2>/dev/null || true
else
  chmod 1770 "$CTL" 2>/dev/null || true
fi

write_atomic() {
  local path="$1" val="$2" mode="${3:-644}" tmp
  # Stage in root-owned $G (0755) via mktemp so symlinks inside user-writable directories can never be followed as root.
  tmp="$(mktemp "${G}/.phxcppcd.XXXXXX")" || return 1
  printf '%s\n' "$val" > "$tmp"
  chmod "$mode" "$tmp" 2>/dev/null || true
  mv -f "$tmp" "$path"
}

# Interruptible sleep + instant SIGTERM exit so launchd (ExitTimeOut=1) never triggers shutdown_stall.
PHX_SLEEP_PID=""
PHX_EXITING=0
phx_sleep() {
  [ "$PHX_EXITING" -eq 1 ] && return 0
  sleep "$1" &
  PHX_SLEEP_PID=$!
  wait "$PHX_SLEEP_PID" 2>/dev/null || true
  PHX_SLEEP_PID=""
}
phx_on_term() {
  PHX_EXITING=1
  [ -n "$PHX_SLEEP_PID" ] && kill "$PHX_SLEEP_PID" 2>/dev/null || true
  exit 0
}
trap phx_on_term INT TERM

# Do NOT block startup waiting for PhxCPPC.kext (~20s after boot): enter the main loop
# immediately so DCN zero-copy, async flip, MSI fence IRQ, and AV1 cap arm on frame #1,
# while PhxCPPC is probed lazily inside the loop as soon as it finishes registering.
cppc_ok="$(sysctl -n debug.phx_cppc_supported 2>/dev/null || echo 0)"
cppc_status_init=0
BOOT_SEC="$(sysctl -n kern.boottime 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="sec"){gsub(/[^0-9]/,"",$(i+2)); print $(i+2); exit}}')"
[[ "$BOOT_SEC" =~ ^[0-9]+$ ]] || BOOT_SEC="$(date +%s)"

last_epp=""
last_clpc_mode=""
last_clpc_prof=""
last_clpc_ac=""
last_choose_cpu=""
last_ecore=""
clpc_cppc_inited=0
last_boost=""
last_gfxoff=""
last_gpucap=""
last_zc=""
zc_fault_seen=""
zc_fault_retries=0
zc_next_retry_ts=0
last_surf_gpu=""
last_vcn=""
last_av1_cap=""
av1_boot_off=0
case " $(sysctl -n kern.bootargs 2>/dev/null || true) " in
  *" -phx_no_av1_cap "*) av1_boot_off=1 ;;
esac
last_sleep_mode=""
last_idle=""
last_awdl=""
last_ax200_aspm=""
last_irq_fence=""
last_rsmu=""
last_tier=""
rsmu_fail=0
rsmu_cool=0
last_fnx_live=""
last_rsmu_sleeps=""
rsmu_wake_defer=0
rsmu_pending=0
prev_sleeps=""
pmset_batt_done=0
zc_auto_done=0
surf_gpu_done=0
prev_ts=""
last_hang_kills=""
last_flight_ts=0
vcn_stuck_streak=0
last_vcn_recover_ts=0
last_state_str=""
last_therm_c=""
# Cached sysctl availability flags (probed once + refreshed lazily during boot_burst)
# Eliminates ~14 redundant sysctl forks per 2s tick to preserve Zen 4 CC6 battery residency.
has_clpc=0
has_choose=0
has_ecore=0
has_gfxoff=0
has_pm_mode=0
has_zc=0
has_drr=0
last_drr=""
last_drr_hz=""
last_drr_idle_ms=""
has_surf_gpu=0
has_av1_cap=0
has_s0ix_ready=0
has_idle_cstate=0
has_irq_fence=0
has_rsmu=0
has_therm_clpc=0
probe_sysctls_done=0
tick=0
src=""

probe_sysctls() {
  local all_keys
  all_keys="$(sysctl -i \
    debug.phxs0ix_clpc debug.phxs0ix_choose_cpu debug.phxs0ix_ecore_cnt debug.phx_pm_gfxoff debug.phx_pm_mode \
    debug.phxfb_zerocopy debug.phxfb_drr debug.nvaccel_surface_gpu_on debug.phx_av1_cap debug.phxs0ix_ready \
    debug.phxs0ix_idle_cstate debug.phx_irq_fence debug.phxs0ix_rsmu_send debug.phxs0ix_clpc_therm_c \
    2>/dev/null || true)"
  [[ "$all_keys" == *"debug.phxs0ix_clpc:"* ]] && has_clpc=1
  [[ "$all_keys" == *"debug.phxs0ix_choose_cpu:"* ]] && has_choose=1
  [[ "$all_keys" == *"debug.phxs0ix_ecore_cnt:"* ]] && has_ecore=1
  [[ "$all_keys" == *"debug.phx_pm_gfxoff:"* ]] && has_gfxoff=1
  [[ "$all_keys" == *"debug.phx_pm_mode:"* ]] && has_pm_mode=1
  [[ "$all_keys" == *"debug.phxfb_zerocopy:"* ]] && has_zc=1
  [[ "$all_keys" == *"debug.phxfb_drr:"* ]] && has_drr=1
  [[ "$all_keys" == *"debug.nvaccel_surface_gpu_on:"* ]] && has_surf_gpu=1
  [[ "$all_keys" == *"debug.phx_av1_cap:"* ]] && has_av1_cap=1
  [[ "$all_keys" == *"debug.phxs0ix_ready:"* ]] && has_s0ix_ready=1
  [[ "$all_keys" == *"debug.phxs0ix_idle_cstate:"* ]] && has_idle_cstate=1
  [[ "$all_keys" == *"debug.phx_irq_fence:"* ]] && has_irq_fence=1
  [[ "$all_keys" == *"debug.phxs0ix_rsmu_send:"* ]] && has_rsmu=1
  [[ "$all_keys" == *"debug.phxs0ix_clpc_therm_c:"* ]] && has_therm_clpc=1
}


# ---- 0b. Boot Acceleration Sequence (Xingyao14 2027-01-01) ----
# 冷启动一次：WindowServer 启动阶段满血 5s 加速开机 -> 均衡档 30s 加速登录/app 拉起 -> 主循环接管默认档。
# boottime 标记防止手动 kickstart 重跑；整个序列结束前主循环不启动，ctl 不参与（避免互相打架）。
BOOTSEQ_FILE="/var/db/phxcppcd.bootseq"
CUR_BOOT="${BOOT_SEC}"
STORED_BOOT=""
[[ -r "$BOOTSEQ_FILE" ]] && read -r STORED_BOOT < "$BOOTSEQ_FILE" 2>/dev/null || true
if [[ "$CUR_BOOT" != "$STORED_BOOT" ]]; then
  echo "$CUR_BOOT" > "$BOOTSEQ_FILE" 2>/dev/null || true
  # 等 WindowServer（最多 120s；开机早期 GPU bringup 未完成时 sysctl 写入失败会被 || true 吞掉）
  for _bq in $(seq 1 60); do
    if pgrep -xq WindowServer >/dev/null 2>&1; then break; fi
    sleep 2
  done
  # Phase 1: 满血 5s（FPPT 75W + STAPM/SPPT 54W + GPU max 2700 + 睿频）
  sysctl -w debug.phxs0ix_rsmu_send="0x15 75000" >/dev/null 2>&1 || true
  sysctl -w debug.phxs0ix_rsmu_send="0x14 54000" >/dev/null 2>&1 || true
  sysctl -w debug.phxs0ix_rsmu_send="0x16 54000" >/dev/null 2>&1 || true
  sysctl -w debug.phx_cppc_boost=1  >/dev/null 2>&1 || true
  sysctl -w debug.phx_pm_mode=0     >/dev/null 2>&1 || true
  sysctl -w debug.phx_pm_gfx_max=2700 >/dev/null 2>&1 || true
  sleep 5
  # Phase 2: 均衡 30s（SPL15W/SPPT25W/FPPT30W + GPU eco 1200）
  sysctl -w debug.phxs0ix_rsmu_send="0x14 15000" >/dev/null 2>&1 || true
  sysctl -w debug.phxs0ix_rsmu_send="0x16 25000" >/dev/null 2>&1 || true
  sysctl -w debug.phxs0ix_rsmu_send="0x15 30000" >/dev/null 2>&1 || true
  sysctl -w debug.phxs0ix_rsmu_send="0x18 28"    >/dev/null 2>&1 || true
  sysctl -w debug.phx_pm_mode=2      >/dev/null 2>&1 || true
  sysctl -w debug.phx_pm_gfx_max=1200 >/dev/null 2>&1 || true
  sleep 30
fi
# Phase 3: 默认档 —— 主循环首个 RSMU tick 重发 profile/54W/tier 覆盖，自动回到 ctl 配置的默认状态。

while [ "$PHX_EXITING" -eq 0 ]; do
  # Check AC/Battery every 4 ticks (~8s with 2s loop) or on first iteration
  if [[ $((tick % 4)) -eq 0 || -z "$src" ]]; then
    case "$(pmset -g ps 2>/dev/null)" in
      *"AC Power"*) src="ac" ;;
      *)            src="batt" ;;
    esac
  fi

  # Zero-fork epoch timestamp via bash builtin when available (fallback to date +%s on bash 3.2)
  if [[ "${BASH_VERSINFO[0]:-3}" -ge 4 ]]; then
    printf -v now_ts '%(%s)T' -1
  else
    now_ts="$(date +%s)"
  fi
  up_sec=$((now_ts - BOOT_SEC))
  # 60-second boot-burst window: keep Battery cold-boot snappy (EPP=128, full GPU boost,
  # native C1) during macOS login & app startup, then seamlessly enter 3.7W power-save.
  boot_burst=0
  [[ "$up_sec" -ge 0 && "$up_sec" -lt 60 ]] && boot_burst=1
  if [[ "$probe_sysctls_done" -eq 0 || ( "$boot_burst" -eq 1 && ( "$has_surf_gpu" -eq 0 || $((tick % 5)) -eq 0 ) ) ]]; then
    probe_sysctls
    [[ "$boot_burst" -eq 0 ]] && probe_sysctls_done=1
  fi
  # Cold-boot GPU bring-up guard: NEVER slam debug.phx_pm_cg / phx_pm_gfxoff / phx_pm_mode /
  # phx_irq_fence / phxfb_zerocopy / phxs0ix_rsmu_send while phxboot.sh is powering up PSP/SMU/MES/CP
  # or arming NMXAccel/PhxAMDFB (before phxboot updates nvmtl-allow.txt & releases debug.phxfb_hold).
  gpu_bringup_active=0
  if [[ ! -e "${G}/phxboot-off" ]]; then
    if [[ -e /var/db/phxboot.pending ]]; then
      if grep -q 'built-in test tools only' /Library/GPUBundles/nvmtl-allow.txt 2>/dev/null; then
        gpu_bringup_active=1
      elif [[ "$(sysctl -n debug.phxfb_hold 2>/dev/null || echo 0)" == "1" ]]; then
        gpu_bringup_active=1
      fi
    elif [[ "$up_sec" -ge 0 && "$up_sec" -lt 20 && "$has_surf_gpu" -eq 0 ]]; then
      # Guard the early launchd window before phxboot.sh touches /var/db/phxboot.pending.
      gpu_bringup_active=1
    fi
  fi
  # Single batched sysctl fork for per-tick live telemetry + SoC temp (replaces 5 separate forks)
  top_sleeps="0"
  zc_faults="0"
  fr_hang=""
  soc_t_raw="0"
  while IFS= read -r _sl; do
    case "$_sl" in
      "debug.phxs0ix_sleeps: "*)   top_sleeps="${_sl#debug.phxs0ix_sleeps: }" ;;
      "debug.phxfb_zc_faults: "*)  zc_faults="${_sl#debug.phxfb_zc_faults: }" ;;
      "debug.phx_hang_stat: "*)    fr_hang="${_sl#debug.phx_hang_stat: }" ;;
      "debug.phx_pm_soc_temp: "*)  soc_t_raw="${_sl#debug.phx_pm_soc_temp: }" ;;
    esac
  done < <(sysctl -i debug.phxs0ix_sleeps debug.phxfb_zc_faults debug.phx_hang_stat debug.phx_pm_soc_temp 2>/dev/null || true)
  woke=0
  if [[ ( -n "$prev_ts" && $((now_ts - prev_ts)) -gt 12 ) || ( -n "$prev_sleeps" && "$top_sleeps" != "$prev_sleeps" ) ]]; then
    woke=1
    phx_sleep 3
    [ "$PHX_EXITING" -eq 1 ] && break
    now_ts="$(date +%s)"
    top_sleeps="$(sysctl -n debug.phxs0ix_sleeps 2>/dev/null || echo "$top_sleeps")"
    [[ "$rsmu_wake_defer" -lt 4 ]] && rsmu_wake_defer=4
    rsmu_pending=1
  fi
  prev_ts="$now_ts"
  prev_sleeps="$top_sleeps"

  # ---- 1. CPU CPPC / EPP + Native Kernel Per-Core CLPC (PhxS0ix v22+) ----
  if [[ "$cppc_ok" != "1" ]]; then
    cppc_ok="$(sysctl -n debug.phx_cppc_supported 2>/dev/null || echo 0)"
    if [[ "$cppc_ok" != "1" && "$cppc_status_init" -eq 0 && "$up_sec" -ge 30 ]]; then
      write_atomic "$STATUS_FILE" "unsupported or PhxCPPC not loaded"
      cppc_status_init=1
    fi
  fi
  mode="auto"
  epp="$AC_EPP"
  clpc_avail="$has_clpc"
  clpc_req="1"
  if [[ -r "${CTL}/clpc" ]]; then
    read -r clpc_req < "${CTL}/clpc" || true
  fi
  clpc_active=0
  if [[ "$cppc_ok" == "1" && ! -e "$OFF" ]]; then
    m="auto"; v=""
    if [[ -r "${CTL}/cppc-mode" ]]; then
      read -r m v < "${CTL}/cppc-mode" || true
    elif [[ -r "${G}/cppc-mode" ]]; then
      read -r m v < "${G}/cppc-mode" || true
    fi
    case "$m" in
      epp)
        if [[ "$v" =~ ^[0-9]+$ ]]; then
          epp=$((10#$v))
          [[ "$epp" -gt 255 ]] && epp=255
        else
          epp="$AC_EPP"
        fi
        mode="epp"
        ;;
      *)
        mode="auto"
        if [[ "$src" == "ac" || "$boot_burst" -eq 1 ]]; then
          epp="$AC_EPP"
        else
          epp="$BATT_EPP"
        fi
        ;;
    esac

    # Determine desired PhxCLPC mode & profile: manual fixed EPP always takes precedence over kernel CLPC.
    want_clpc=""
    want_clpc_prof="auto"
    want_clpc_ac="1"
    [[ "$src" == "batt" && "$boot_burst" -eq 0 ]] && want_clpc_ac="0"
    if [[ "$clpc_avail" -eq 1 ]]; then
      if [[ "$mode" == "epp" ]]; then
        want_clpc="1"
        want_clpc_prof="manual"
      else
        case "$clpc_req" in
          auto|2|balanced) want_clpc="2"; want_clpc_prof="auto" ;;
          sprint)          want_clpc="2"; want_clpc_prof="sprint" ;;
          eco)             want_clpc="2"; want_clpc_prof="eco" ;;
          0)               want_clpc="0"; want_clpc_prof="off" ;;
          *)               want_clpc="1"; want_clpc_prof="telem" ;;
        esac
      fi
    fi

    if [[ "$want_clpc" == "2" ]]; then
      clpc_active=1
      if [[ "$clpc_cppc_inited" -eq 0 || "$woke" -eq 1 || "$last_clpc_mode" != "2" || "$want_clpc_prof" != "$last_clpc_prof" ]]; then
        sysctl -w debug.phx_cppc_enable=1 >/dev/null 2>&1 || true
        sysctl -w debug.phx_cppc_max=-2 debug.phx_cppc_min=-2 "debug.phx_cppc_epp=${epp}" >/dev/null 2>&1 || true
        sysctl -w debug.phx_cppc_apply=1 >/dev/null 2>&1 || true
        case "$want_clpc_prof" in
          sprint)
            sysctl -w \
              debug.phxs0ix_clpc_use_task_qos=2 \
              debug.phxs0ix_clpc_idle_epp_ac=-1 debug.phxs0ix_clpc_idle_epp_dc=-1 \
              debug.phxs0ix_clpc_epp_rt_ac=0 debug.phxs0ix_clpc_epp_fg_ac=16 debug.phxs0ix_clpc_epp_norm_ac=80 debug.phxs0ix_clpc_epp_util_ac=160 debug.phxs0ix_clpc_epp_bg_ac=224 \
              debug.phxs0ix_clpc_epp_rt_dc=16 debug.phxs0ix_clpc_epp_fg_dc=32 debug.phxs0ix_clpc_epp_norm_dc=96 debug.phxs0ix_clpc_epp_util_dc=160 debug.phxs0ix_clpc_epp_bg_dc=176 \
              debug.phxs0ix_clpc_bg_cap=1 debug.phxs0ix_clpc_rt_cstate=1 >/dev/null 2>&1 || true
            sysctl -w debug.phxs0ix_clpc_dc_max_fg=0 debug.phxs0ix_clpc_dc_max_norm=0 >/dev/null 2>&1 || true
            ;;
          eco)
            # Keep BOTH AC and Battery idle_epp=-1 (0-WRMSR idle invariant: avoids 8k-20k WRMSR/s
            # SMU mailbox contention, 1.4ms IF=0 stalls, and S0i3 wake lockups on AC & Battery).
            sysctl -w \
              debug.phxs0ix_clpc_use_task_qos=2 \
              debug.phxs0ix_clpc_idle_epp_ac=-1 debug.phxs0ix_clpc_idle_epp_dc=-1 \
              debug.phxs0ix_clpc_epp_rt_ac=0 debug.phxs0ix_clpc_epp_fg_ac=32 debug.phxs0ix_clpc_epp_norm_ac=112 debug.phxs0ix_clpc_epp_util_ac=176 debug.phxs0ix_clpc_epp_bg_ac=224 \
              debug.phxs0ix_clpc_epp_rt_dc=32 debug.phxs0ix_clpc_epp_fg_dc=112 debug.phxs0ix_clpc_epp_norm_dc=176 debug.phxs0ix_clpc_epp_util_dc=216 debug.phxs0ix_clpc_epp_bg_dc=232 \
              debug.phxs0ix_clpc_bg_cap=3 debug.phxs0ix_clpc_rt_cstate=1 >/dev/null 2>&1 || true
            sysctl -w debug.phxs0ix_clpc_dc_max_fg=168 debug.phxs0ix_clpc_dc_max_norm=145 >/dev/null 2>&1 || true
            ;;
          *)
            # Empirically tuned White-Mac Race-to-Idle Golden Profile (v22.6.1 Zen 4 V/f Knee):
            # BOTH AC & Battery MUST keep idle_epp=-1 (0-WRMSR idle invariant -> ~15 us IF=0
            # callback; idle_epp>=0 on either AC or Battery caused 8k-20k WRMSR/s SMU mailbox
            # contention, 1.42-1.45 ms IF=0 stalls, +0.6-0.9W idle core overhead & S0i3 wake hangs).
            # Interleaved Battery A/B/A/B proved FG=48/NORM=136/UTIL=184/BG=192 + bg_cap=1 delivers
            # +36.7% faster PRI=4 icon rendering & 79.7-80.8% CC6, while dc_max_fg=180 (~4.5 GHz)
            # & dc_max_norm=152 (~3.95 GHz) clip the wasteful 4.4-5.1 GHz 1.35V idle-timer cliff
            # (reclaiming ~0.25W quiet sock/VDD power with zero responsiveness loss).
            sysctl -w \
              debug.phxs0ix_clpc_use_task_qos=2 \
              debug.phxs0ix_clpc_idle_epp_ac=-1 debug.phxs0ix_clpc_idle_epp_dc=-1 \
              debug.phxs0ix_clpc_epp_rt_ac=0 debug.phxs0ix_clpc_epp_fg_ac=32 debug.phxs0ix_clpc_epp_norm_ac=96 debug.phxs0ix_clpc_epp_util_ac=176 debug.phxs0ix_clpc_epp_bg_ac=224 \
              debug.phxs0ix_clpc_epp_rt_dc=16 debug.phxs0ix_clpc_epp_fg_dc=48 debug.phxs0ix_clpc_epp_norm_dc=136 debug.phxs0ix_clpc_epp_util_dc=184 debug.phxs0ix_clpc_epp_bg_dc=192 \
              debug.phxs0ix_clpc_bg_cap=1 debug.phxs0ix_clpc_rt_cstate=1 >/dev/null 2>&1 || true
            sysctl -w debug.phxs0ix_clpc_dc_max_fg=180 debug.phxs0ix_clpc_dc_max_norm=152 >/dev/null 2>&1 || true
            ;;
        esac
        sysctl -w "debug.phxs0ix_clpc_ac=${want_clpc_ac}" >/dev/null 2>&1 || true
        # PhxS0ix v22.3+/v22.5+: asymmetric down-EPP WRMSR hysteresis (Battery 4.0 ms / AC 1.5 ms,
        # 0 us up-boost) + Battery CC6-aware core packing + BG/UTIL SMT packing (ignored on older kexts).
        want_hold_us=1500
        [[ "$want_clpc_ac" == "0" ]] && want_hold_us=4000
        sysctl -w "debug.phxs0ix_clpc_down_hold_us=${want_hold_us}" debug.phxs0ix_choose_pack=1 debug.phxs0ix_choose_bg_smt=1 >/dev/null 2>&1 || true
        if sysctl -w debug.phxs0ix_clpc=2 >/dev/null 2>&1; then
          clpc_cppc_inited=1
          last_clpc_mode="2"
          last_clpc_prof="$want_clpc_prof"
          last_clpc_ac="$want_clpc_ac"
          last_epp="clpc:${want_clpc_prof}:${want_clpc_ac}"
          write_atomic "$STATUS_FILE" "clpc:${want_clpc_prof} ac=${want_clpc_ac} src=${src} updated=$(date '+%H:%M:%S')"
        else
          clpc_active=0
        fi
      elif [[ "$want_clpc_ac" != "$last_clpc_ac" ]]; then
        want_hold_us=1500
        [[ "$want_clpc_ac" == "0" ]] && want_hold_us=4000
        sysctl -w "debug.phxs0ix_clpc_ac=${want_clpc_ac}" "debug.phxs0ix_clpc_down_hold_us=${want_hold_us}" >/dev/null 2>&1 || true
        last_clpc_ac="$want_clpc_ac"
        last_epp="clpc:${want_clpc_prof}:${want_clpc_ac}"
        write_atomic "$STATUS_FILE" "clpc:${want_clpc_prof} ac=${want_clpc_ac} src=${src} updated=$(date '+%H:%M:%S')"
      fi
    else
      if [[ "$clpc_avail" -eq 1 && -n "$want_clpc" && ( "$want_clpc" != "$last_clpc_mode" || "$want_clpc_ac" != "$last_clpc_ac" || "$woke" -eq 1 ) ]]; then
        sysctl -w "debug.phxs0ix_clpc_ac=${want_clpc_ac}" "debug.phxs0ix_clpc=${want_clpc}" >/dev/null 2>&1 || true
        last_clpc_mode="$want_clpc"
        last_clpc_ac="$want_clpc_ac"
      fi
      if [[ "$epp" != "$last_epp" || "$woke" -eq 1 ]]; then
        sysctl -w debug.phx_cppc_enable=1 >/dev/null 2>&1 || true
        sysctl -w debug.phx_cppc_max=-2 debug.phx_cppc_min=-2 "debug.phx_cppc_epp=${epp}" >/dev/null 2>&1 || true
        sysctl -w debug.phx_cppc_apply=1 >/dev/null 2>&1 || true
        write_atomic "$STATUS_FILE" "${mode} epp=${epp} src=${src} updated=$(date '+%H:%M:%S')"
        last_epp="$epp"
      fi
    fi

    # ---- 1b. Preferred-Core + SMT-Aware pmChooseCPU (PhxS0ix v22.1+) ----
    if [[ "$has_choose" -eq 1 ]]; then
      ch_req="1"
      if [[ -r "${CTL}/choose-cpu" ]]; then
        read -r ch_req < "${CTL}/choose-cpu" || true
      fi
      want_ch="1"
      case "$ch_req" in
        auto|2) want_ch="2" ;;
        0)      want_ch="0" ;;
        *)      want_ch="1" ;;
      esac
      if [[ "$want_ch" != "$last_choose_cpu" || "$woke" -eq 1 ]]; then
        sysctl -w "debug.phxs0ix_choose_cpu=${want_ch}" >/dev/null 2>&1 || true
        last_choose_cpu="$want_ch"
      fi
    fi

    # ---- 1c. Software-Defined Virtual E-Core Cluster (PhxS0ix v22.7+, Battery BG/UTIL caging) ----
    if [[ "$has_ecore" -eq 1 ]]; then
      ec_req="auto"
      if [[ -r "${CTL}/ecore" ]]; then
        read -r ec_req < "${CTL}/ecore" || true
      fi
      want_ec_cnt="2"
      want_ec_cap="108"
      case "$ec_req" in
        0|off)    want_ec_cnt="0"; want_ec_cap="0" ;;
        1|7p1e)   want_ec_cnt="1"; want_ec_cap="108" ;;
        2-eco)    want_ec_cnt="2"; want_ec_cap="84" ;;
        2-nom)    want_ec_cnt="2"; want_ec_cap="0" ;;
        *)        want_ec_cnt="2"; want_ec_cap="108" ;;
      esac
      want_ec_key="${want_ec_cnt}:${want_ec_cap}"
      if [[ "$want_ec_key" != "$last_ecore" || "$woke" -eq 1 ]]; then
        sysctl -w "debug.phxs0ix_ecore_cnt=${want_ec_cnt}" "debug.phxs0ix_ecore_max_perf=${want_ec_cap}" >/dev/null 2>&1 || true
        last_ecore="$want_ec_key"
      fi
    fi

    # ---- 2. CPU Boost ----
    boost_req=""
    if [[ -r "${CTL}/cppc-boost" ]]; then
      read -r boost_req < "${CTL}/cppc-boost" || true
    fi
    if [[ "$boost_req" == "0" || "$boost_req" == "1" ]]; then
      if [[ "$boost_req" != "$last_boost" || "$woke" -eq 1 ]]; then
        sysctl -w "debug.phx_cppc_boost=${boost_req}" >/dev/null 2>&1 || true
        last_boost="$boost_req"
      fi
    fi
  elif [[ -e "$OFF" ]]; then
    if [[ "$clpc_avail" -eq 1 && "$last_clpc_mode" != "0" ]]; then
      sysctl -w debug.phxs0ix_clpc=0 >/dev/null 2>&1 || true
      last_clpc_mode="0"
    fi
    write_atomic "$STATUS_FILE" "disabled (cppc-off present)"
  fi

  # ---- 3. GPU GFXOFF + Clock Gating ----
  gfxoff_req=""
  if [[ -r "${CTL}/gfxoff" ]]; then
    read -r gfxoff_req < "${CTL}/gfxoff" || true
  fi
  if [[ ( "$gfxoff_req" == "0" || "$gfxoff_req" == "1" ) && "$has_gfxoff" -eq 1 && "$gpu_bringup_active" -eq 0 && "$has_surf_gpu" -eq 1 ]]; then
    if [[ "$gfxoff_req" != "$last_gfxoff" || "$woke" -eq 1 ]]; then
      if [[ "$gfxoff_req" == "1" ]]; then
        # Defer re-enabling GFXOFF on wake while edp-on.sh / wake_vcn() may still hold the DMUB lock,
        # or right after phxboot releases the panel before the first WindowServer frame lands.
        if [[ "$woke" -eq 1 && -d "${RUN_DIR}/hdmid.lock" ]]; then
          last_gfxoff=""
        elif [[ -e /var/db/phxboot.pending && "$(sysctl -n debug.nvaccel_iop_ok 2>/dev/null || echo 0)" -le 0 ]]; then
          last_gfxoff=""
        else
          rm -f "${G}/gfxoff-off"
          sysctl -w debug.phx_pm_cg=1 debug.phx_pm_gfxoff=1 >/dev/null 2>&1 || true
          last_gfxoff="$gfxoff_req"
        fi
      else
        touch "${G}/gfxoff-off"
        sysctl -w debug.phx_pm_gfxoff=0 debug.phx_pm_cg=0 >/dev/null 2>&1 || true
        last_gfxoff="$gfxoff_req"
      fi
    fi
  fi

  # ---- 4. GPU Frequency Cap Policy (PhxBringup SMU) ----
  gpucap_req="auto"
  if [[ -r "${CTL}/gpu-cap" ]]; then
    read -r gpucap_req < "${CTL}/gpu-cap" || true
  fi
  case "$gpucap_req" in
    eco|silent|max|race|race-max|auto) ;;
    *) gpucap_req="auto" ;;
  esac
  if [[ "$gpucap_req" == "auto" ]]; then
    if [[ "$boot_burst" -eq 1 && "$src" == "batt" ]]; then
      gpucap_target="auto:boot"
    else
      gpucap_target="auto:${src}"
    fi
  elif [[ "$gpucap_req" == "race" ]]; then
    gpucap_target="race:${src}"
  elif [[ "$gpucap_req" == "race-max" ]]; then
    gpucap_target="race:ac"
  else
    gpucap_target="$gpucap_req"
  fi
  if [[ ( "$gpucap_target" != "$last_gpucap" || "$woke" -eq 1 ) && "$has_pm_mode" -eq 1 && "$gpu_bringup_active" -eq 0 && "$has_surf_gpu" -eq 1 ]]; then
    case "$gpucap_target" in
      auto:ac)
        sysctl -w debug.phx_pm_mode=0 debug.phx_pm_gfx_max=0 debug.phx_pm_gfxoff_delay_ms=100 >/dev/null 2>&1 || true
        ;;
      auto:boot)
        sysctl -w debug.phx_pm_mode=0 debug.phx_pm_gfx_max=0 debug.phx_pm_gfxoff_delay_ms=100 >/dev/null 2>&1 || true
        ;;
      auto:batt)
        sysctl -w debug.phx_pm_gfx_max=1200 debug.phx_pm_mode=2 debug.phx_pm_gfxoff_delay_ms=60 >/dev/null 2>&1 || true
        ;;
      race:ac)
        if sysctl -n debug.phx_pm_race_idle_cap >/dev/null 2>&1; then
          # PhxBringup Build 77..85 event-driven Race-to-Idle GPU DPM (mode 3, AC):
          # Sweet-spot 1400 MHz Retina-120Hz ceiling + pm_up=55 / burst_subs=40 + Build 85
          # burst_busy=25 & fast GFXOFF timer + Build 80 deferred TLB + 30ms GFXOFF delay.
          sysctl -w debug.phx_pm_gfx_max=0 debug.phx_pm_race_idle_cap=1400 debug.phx_pm_up=55 debug.phx_pm_race_burst_subs=40 debug.phx_pm_race_fast_ms=50 debug.phx_pm_mode=3 debug.phx_pm_gfxoff_delay_ms=30 debug.phx_tlb_defer=1 >/dev/null 2>&1 || true
          sysctl -w debug.phx_pm_race_burst_busy=25 debug.phx_pm_gfxoff_fast=1 >/dev/null 2>&1 || true
        else
          sysctl -w debug.phx_pm_mode=0 debug.phx_pm_gfx_max=0 debug.phx_pm_gfxoff_delay_ms=30 >/dev/null 2>&1 || true
        fi
        ;;
      race:batt|race)
        if sysctl -n debug.phx_pm_race_idle_cap >/dev/null 2>&1; then
          # Battery Race-to-Idle RDNA 3 V/f Knee sweet spot (Build 85):
          # 1000 MHz quiet desktop ceiling + 1500 MHz Battery burst ceiling (clips the cubic
          # 1.5-2.7 GHz voltage cliff that burned 18-25 W VDD & hit throttler=1538 on animated
          # Electron/Chrome tabs while keeping 60/120 Hz desktop & 4K VCN video silky smooth;
          # AC race:ac stays uncapped at 2700 MHz, and ctl/gpu-cap=race-max unlocks 2700 MHz on Battery)
          # + pm_up=55 + burst_subs=48 / burst_busy=40 + 10ms fast GFXOFF timer + deferred TLB.
          sysctl -w debug.phx_pm_gfx_max=1500 debug.phx_pm_race_idle_cap=1000 debug.phx_pm_up=55 debug.phx_pm_race_burst_subs=48 debug.phx_pm_race_fast_ms=50 debug.phx_pm_mode=3 debug.phx_pm_gfxoff_delay_ms=10 debug.phx_tlb_defer=1 >/dev/null 2>&1 || true
          sysctl -w debug.phx_pm_race_burst_busy=40 debug.phx_pm_gfxoff_fast=1 >/dev/null 2>&1 || true
        else
          sysctl -w debug.phx_pm_gfx_max=1200 debug.phx_pm_mode=2 debug.phx_pm_gfxoff_delay_ms=30 >/dev/null 2>&1 || true
        fi
        ;;
      eco)
        sysctl -w debug.phx_pm_gfx_max=1200 debug.phx_pm_mode=2 debug.phx_pm_gfxoff_delay_ms=60 >/dev/null 2>&1 || true
        ;;
      silent)
        sysctl -w debug.phx_pm_gfx_max=800 debug.phx_pm_mode=1 debug.phx_pm_gfxoff_delay_ms=50 >/dev/null 2>&1 || true
        ;;
      max)
        sysctl -w debug.phx_pm_gfx_max=2700 debug.phx_pm_mode=0 debug.phx_pm_gfxoff_delay_ms=100 >/dev/null 2>&1 || true
        ;;
    esac
    last_gpucap="$gpucap_target"
  fi

  # ---- 5. DCN 3.1.4 Hardware Zero-Copy Scanout (PhxAMDFB VMID15) ----
  # Issue #8 cold-boot gate: phxboot.sh arms the panel on the SSE (VMID=0) path and watches WindowServer for
  # ~90 s while /var/db/phxboot.pending exists. Enabling VMID15 before that settles races boot arming and
  # gives a white panel with no VM fault. Only allow 0->1 once canary is gone, uptime >= 100 s and IOP is live.
  zc_boot_ready=0
  zc_iop_probe="$(sysctl -n debug.nvaccel_iop_ok 2>/dev/null || echo 0)"
  if [[ ! -e /var/db/phxboot.pending && "$up_sec" -ge 100 && "$zc_iop_probe" =~ ^[0-9]+$ && "$zc_iop_probe" -gt 0 ]]; then
    zc_boot_ready=1
  fi
  # One-shot migration: when the previously disabled zero-copy should be verified on the next boot with the
  # fixed kext, ctl/zc-enable-after-reboot asks the daemon to flip ctl/zerocopy back to 1 once boot is ready
  # (never during the phxboot canary/90 s watch window).
  if [[ -e "${CTL}/zc-enable-after-reboot" && "$zc_boot_ready" -eq 1 && "$up_sec" -ge 100 && "$up_sec" -le 420 ]]; then
    echo 1 > "${CTL}/zerocopy"
    chmod 644 "${CTL}/zerocopy" 2>/dev/null || true
    rm -f "${G}/zerocopy-off" 2>/dev/null || true
    rm -f "${CTL}/zc-enable-after-reboot" 2>/dev/null || true
  fi
  # Boot-safe enable + fault breaker with bounded retry:
  #  - never enable before WindowServer DisplayPipe is live (nvaccel_iop_ok>0) and >=12 s after boot
  #    (cold-boot early flip was tripping a DCN VM fault at ~96 flips during login transition).
  #  - on any DCN VM fault: disable immediately, retry at most 3 times, 120 s apart, after login settled.
  if [[ "$has_zc" -eq 1 && "$gpu_bringup_active" -eq 0 && "$has_surf_gpu" -eq 1 ]]; then
    zc_req=""
    if [[ -r "${CTL}/zerocopy" ]]; then
      read -r zc_req < "${CTL}/zerocopy" || true
    fi
    [[ "$zc_faults" =~ ^[0-9]+$ ]] || zc_faults=0
    if [[ -z "$zc_fault_seen" ]]; then zc_fault_seen="$zc_faults"; fi
    if [[ "$zc_faults" -gt "$zc_fault_seen" ]]; then
      zc_fault_seen="$zc_faults"
      zc_fault_retries=$((zc_fault_retries + 1))
      zc_next_retry_ts=$((now_ts + 120))
      sysctl -w debug.phxfb_zerocopy=0 >/dev/null 2>&1 || true
      last_zc="0"
    fi
    iop_ok="$(sysctl -n debug.nvaccel_iop_ok 2>/dev/null || echo 0)"
    if [[ "$zc_req" == "0" ]]; then
      if [[ "$last_zc" != "0" ]]; then
        touch "${G}/zerocopy-off"
        sysctl -w debug.phxfb_zerocopy=0 >/dev/null 2>&1 || true
        last_zc="0"
      fi
    elif [[ "$zc_req" == "1" ]]; then
      # Explicit enable always wins over a stale zerocopy-off latch (fault handling uses the retry gate below).
      rm -f "${G}/zerocopy-off" 2>/dev/null || true
      cur_zc="$(sysctl -n debug.phxfb_zerocopy 2>/dev/null || echo 0)"
      if [[ "$cur_zc" != "1" && "$zc_boot_ready" -eq 1 && "$iop_ok" -gt 0 && "$zc_fault_retries" -lt 3 && "$now_ts" -ge "$zc_next_retry_ts" ]]; then
        rm -f "${G}/zerocopy-off"
        sysctl -w debug.phxfb_zerocopy=1 >/dev/null 2>&1 || true
        last_zc="1"
        zc_auto_done=1
      fi
    elif [[ "$zc_auto_done" -eq 0 && ! -e "${G}/zerocopy-off" && "$zc_boot_ready" -eq 1 && "$iop_ok" -gt 0 ]]; then
      sysctl -w debug.phxfb_zerocopy=1 >/dev/null 2>&1 || true
      zc_auto_done=1
      last_zc="1"
    fi
  fi

  # ---- 5a. DCN 3.1.4 eDP Hardware ProMotion DRR (opt-in 48<->120Hz zero-mode-switch) ----
  if [[ "$has_drr" -eq 1 && "$gpu_bringup_active" -eq 0 ]]; then
    drr_req=""
    if [[ -r "${CTL}/drr" ]]; then
      read -r drr_req < "${CTL}/drr" || true
    elif [[ -e "${G}/drr-on" ]]; then
      drr_req="1"
    fi
    if [[ "$drr_req" == "0" || "$drr_req" == "1" ]]; then
      if [[ "$drr_req" != "$last_drr" ]]; then
        if [[ "$drr_req" == "1" ]]; then
          touch "${G}/drr-on"
          sysctl -w debug.phxfb_drr=1 >/dev/null 2>&1 || true
        else
          rm -f "${G}/drr-on"
          sysctl -w debug.phxfb_drr=0 >/dev/null 2>&1 || true
        fi
        last_drr="$drr_req"
      fi
      # Apple ProMotion idle-drop hold: 400ms on Battery (drops to 48Hz even between 500-600ms
      # blinking text-cursor ticks!), 600ms on AC; snaps back to 60/120Hz in <1 VBLANK on flip.
      if [[ "$drr_req" == "1" ]]; then
        want_drr_idle_ms=600
        [[ "$src" == "batt" ]] && want_drr_idle_ms=400
        if [[ "$want_drr_idle_ms" != "$last_drr_idle_ms" || "$woke" -eq 1 ]]; then
          sysctl -w "debug.phxfb_drr_idle_ms=${want_drr_idle_ms}" >/dev/null 2>&1 || true
          last_drr_idle_ms="$want_drr_idle_ms"
        fi
      fi
    fi
    if [[ -r "${CTL}/drr-hz" ]]; then
      drr_hz_req=""
      read -r drr_hz_req < "${CTL}/drr-hz" || true
      if [[ "$drr_hz_req" =~ ^[0-9]+$ && "$drr_hz_req" != "$last_drr_hz" ]]; then
        sysctl -w "debug.phxfb_drr_hz=${drr_hz_req}" >/dev/null 2>&1 || true
        last_drr_hz="$drr_hz_req"
      fi
    fi
  fi

  # ---- 5b. WindowServer Host-Surface Sync (Fix Physical-Display Scroll/Hover Ghosting) ----
  # Upstream default debug.nvaccel_surface_gpu_on=1 lets WindowServer swap host-imported
  # IOSurface framebuffers asynchronously before RADV finishes compositing, causing
  # physical-display scroll/hover ghosting (while ScreenCaptureKit recordings look sharp).
  # Enforce =0 by default; override by touching /Users/Shared/gpu/surf-async-on or ctl/surf-sync=0.
  if [[ "$has_surf_gpu" -eq 1 ]]; then
    want_surf_gpu=0
    if [[ -e "${G}/surf-async-on" ]]; then
      want_surf_gpu=1
    elif [[ -r "${CTL}/surf-sync" ]]; then
      ss_req=""
      read -r ss_req < "${CTL}/surf-sync" || true
      [[ "$ss_req" == "0" ]] && want_surf_gpu=1
    fi
    if [[ "$surf_gpu_done" -eq 0 || "$want_surf_gpu" != "$last_surf_gpu" || "$woke" -eq 1 ]]; then
      sysctl -w "debug.nvaccel_surface_gpu_on=${want_surf_gpu}" >/dev/null 2>&1 || true
      last_surf_gpu="$want_surf_gpu"
      surf_gpu_done=1
    fi
  fi

  # ---- 6. VCN 4.0.2 VideoToolbox Hardware Codec Policy (PhxVADriver) ----
  vcn_req=""
  if [[ -r "${CTL}/vcn" ]]; then
    read -r vcn_req < "${CTL}/vcn" || true
  fi
  if [[ -n "$vcn_req" && "$vcn_req" != "$last_vcn" ]]; then
    case "$vcn_req" in
      full)
        rm -f /Library/GPUBundles/phxva-off /Library/GPUBundles/phxva-no-enc
        killall VTDecoderXPCService VTEncoderXPCService 2>/dev/null || true
        last_vcn="full"
        ;;
      decode)
        rm -f /Library/GPUBundles/phxva-off
        touch /Library/GPUBundles/phxva-no-enc
        killall VTDecoderXPCService VTEncoderXPCService 2>/dev/null || true
        last_vcn="decode"
        ;;
      off)
        touch /Library/GPUBundles/phxva-off
        killall VTDecoderXPCService VTEncoderXPCService 2>/dev/null || true
        last_vcn="off"
        ;;
    esac
  fi

  # ---- 6b. System-wide AV1 Hardware Decode Capability Sync (PhxAccel debug.phx_av1_cap) ----
  # Sync IOAVDAV1DecodeCapabilities on NMXAccel with AV1/VCN kill-switches so
  # VTIsHardwareDecodeSupported('av01') Call #1 (Safari/WebKit/CLI) honors all kill-switches.
  if [[ "$has_av1_cap" -eq 1 ]]; then
    want_av1_cap=1
    if [[ "$av1_boot_off" -eq 1 || -e "${G}/av1-hw-off" || -e /Library/GPUBundles/phxav1-off || -e /Library/GPUBundles/phxva-off ]]; then
      want_av1_cap=0
    fi
    if [[ "$want_av1_cap" != "$last_av1_cap" || "$woke" -eq 1 ]]; then
      cur_av1_cap="$(sysctl -n debug.phx_av1_cap 2>/dev/null || echo "")"
      if [[ "$cur_av1_cap" != "$want_av1_cap" ]]; then
        sysctl -w "debug.phx_av1_cap=${want_av1_cap}" >/dev/null 2>&1 || true
      fi
      last_av1_cap="$want_av1_cap"
    fi
  fi

  # ---- 7. Sleep Mode Policy (PhxS0ix + local.phxs0ixd) ----
  # NEVER enable sleep while /var/db/phxboot.pending (90s boot canary) is still present!
  # LOCAL SAFETY (Xingyao14-255): board has no EC.ECS3/S0i3; keep S4/PhxSleepPolicy. Only run when ctl/sleep-mode exists.
  if [[ ! -e /var/db/phxboot.pending && "$has_s0ix_ready" -eq 1 && -r "${CTL}/sleep-mode" ]]; then
    sleep_req=""
    if [[ -r "${CTL}/sleep-mode" ]]; then
      read -r sleep_req < "${CTL}/sleep-mode" || true
    fi
    case "$sleep_req" in
      s0i3|shallow|display) ;;
      *)
        sleep_req="s0i3"
        write_atomic "${CTL}/sleep-mode" "$sleep_req" 644
        chown "${CTL_OWNER}:staff" "${CTL}/sleep-mode" 2>/dev/null || true
        ;;
    esac
    if [[ "$pmset_batt_done" -eq 0 ]]; then
      pmset -a tcpkeepalive 0 proximitywake 0 womp 0 >/dev/null 2>&1 || true
      pmset_batt_done=1
    fi
    if [[ "$sleep_req" != "$last_sleep_mode" || "$woke" -eq 1 ]]; then
      case "$sleep_req" in
        s0i3)
          sysctl -w debug.phx_deep_idle_resume=1 debug.phxs0ix_cstate=2 debug.phxs0ix_oshint=1 debug.phxs0ix_hpetfix=1 debug.phxs0ix_gpe_only=1 debug.phxs0ix_gpe_mask=51464 debug.phxs0ix_gpe_clear=1 debug.phxs0ix_ec_drain=1 debug.phxs0ix_gpio_wake=7 debug.phxs0ix_gpio_pin=0 debug.phxs0ix_ec_mods=11 debug.phxs0ix_trace_cmos=127 debug.phxs0ix_trace_awake=0 debug.phx_wake_cmos=0 debug.phxs0ix_d3hot=64 debug.phxs0ix_lps0=0 debug.phxs0ix_pc6_en=0 debug.phxs0ix_aspm_l12=0 debug.phxs0ix_acpi_ps3=0 debug.phx_pm_dcn_s0i3=127 debug.phx_pm_vcn_s0i3=1 >/dev/null 2>&1 || true
          if [[ ! -e "${RUN_DIR}/s0i3-test-active" && ! -e /Users/Shared/gpu/allow-rtc-wake ]]; then
            sysctl -w debug.phxs0ix_no_rtc_wake=1 >/dev/null 2>&1 || true
          fi
          pmset -a disablesleep 0 hibernatemode 0 standby 0 autopoweroff 0 >/dev/null 2>&1 || true
          pmset -a tcpkeepalive 0 proximitywake 0 womp 0 >/dev/null 2>&1 || true
          ;;
        shallow)
          sysctl -w debug.phx_deep_idle_resume=1 debug.phxs0ix_cstate=2 debug.phxs0ix_oshint=0 debug.phxs0ix_hpetfix=1 debug.phxs0ix_gpe_only=1 debug.phxs0ix_gpe_mask=51464 debug.phxs0ix_gpe_clear=1 debug.phxs0ix_ec_drain=1 debug.phxs0ix_gpio_wake=7 debug.phxs0ix_gpio_pin=0 debug.phxs0ix_ec_mods=11 debug.phxs0ix_d3hot=0 debug.phxs0ix_lps0=0 debug.phxs0ix_pc6_en=0 debug.phxs0ix_aspm_l12=0 debug.phxs0ix_acpi_ps3=0 debug.phx_pm_dcn_s0i3=0 debug.phx_pm_vcn_s0i3=0 >/dev/null 2>&1 || true
          pmset -a disablesleep 0 hibernatemode 0 standby 0 autopoweroff 0 >/dev/null 2>&1 || true
          pmset -a tcpkeepalive 0 proximitywake 0 womp 0 >/dev/null 2>&1 || true
          ;;
        display)
          sysctl -w debug.phx_pm_dcn_s0i3=0 debug.phx_pm_vcn_s0i3=0                     debug.phxs0ix_d3hot=0 debug.phxs0ix_gpe_only=1 >/dev/null 2>&1 || true
          pmset -a disablesleep 1 >/dev/null 2>&1 || true
          pmset -a tcpkeepalive 0 proximitywake 0 womp 0 >/dev/null 2>&1 || true
          ;;
      esac
      last_sleep_mode="$sleep_req"
    fi
  fi

  # ---- 8. Opt-in Runtime C2/CC6 Idle (PhxS0ix v19+ MachineIdle) ----
  # "auto" (recommended): C1 HLT (0) on AC for zero S0i3 wake risk, Adaptive C2/CC6 (3) on Battery for 3.7W idle.
  if [[ -r "${CTL}/idle-cstate" && "$has_idle_cstate" -eq 1 ]]; then
    idle_req=""
    read -r idle_req < "${CTL}/idle-cstate" || true
    idle_val=""
    case "$idle_req" in
      auto)
        if [[ "$src" == "batt" && "$boot_burst" -eq 0 ]]; then
          idle_val="3"
        else
          idle_val="0"
        fi
        ;;
      0|1|2|3) idle_val="$idle_req" ;;
    esac
    if [[ -n "$idle_val" && ( "$idle_val" != "$last_idle" || "$woke" -eq 1 ) ]]; then
      sysctl -w "debug.phxs0ix_idle_cstate=${idle_val}" >/dev/null 2>&1 || true
      last_idle="$idle_val"
    fi
  fi

  # ---- 9. Opt-in AWDL AirDrop Duty Cycle Policy (ctl/awdl: on | off | auto) ----
  if [[ -r "${CTL}/awdl" ]]; then
    awdl_req=""
    read -r awdl_req < "${CTL}/awdl" || true
    want_awdl=""
    case "$awdl_req" in
      off)  want_awdl="down" ;;
      on)   want_awdl="up" ;;
      auto) [[ "$src" == "batt" ]] && want_awdl="down" || want_awdl="up" ;;
    esac
    if [[ -n "$want_awdl" && ( "$want_awdl" != "$last_awdl" || "$woke" -eq 1 ) ]]; then
      ifconfig awdl0 "$want_awdl" >/dev/null 2>&1 || true
      last_awdl="$want_awdl"
    fi
  fi

  # ---- 10. Opt-in Runtime PCIe ASPM L1.2 (ctl/ax200-aspm: 1 | 0) ----
  if [[ -r "${CTL}/ax200-aspm" && ! -e /var/db/phxboot.pending && "$has_s0ix_ready" -eq 1 ]]; then
    aspm_req=""
    read -r aspm_req < "${CTL}/ax200-aspm" || true
    if [[ "$aspm_req" == "1" ]]; then
      aspm_need=0
      if [[ "$last_ax200_aspm" != "1" || "$woke" -eq 1 ]]; then
        aspm_need=1
      elif [[ $((tick % 3)) -eq 0 ]]; then
        aspm_now="$(sysctl -n debug.phxs0ix_pcie_aspm 2>/dev/null || true)"
        [[ "$aspm_now" == *"2:0.0(8086:2723) ASPM=0"* ]] && aspm_need=1
      fi
      if [[ "$aspm_need" -eq 1 ]]; then
        sysctl -w debug.phxs0ix_ps3_pulse=2048 >/dev/null 2>&1 || true
        sysctl -w debug.phxs0ix_ps3_pulse=1024 >/dev/null 2>&1 || true
        last_ax200_aspm="1"
      fi
    elif [[ "$aspm_req" == "0" && "$last_ax200_aspm" == "1" ]]; then
      sysctl -w debug.phxs0ix_ps3_pulse=2048 >/dev/null 2>&1 || true
      last_ax200_aspm="0"
    fi
  fi

  # ---- 11. Opt-in IH v6.0 Hardware MSI Fence Wakeup (ctl/irq-fence: 0 | 1) ----
  # Defer until phxboot.sh finishes powering up GC & claiming NMXAccel (has_surf_gpu=1, gpu_bringup_active=0)
  # so IH v6.0 / BIF_INT_CNTL / CP_INT_CNTL_RING0 MMIO writes NEVER race bringup5.sh / mesboot.
  if [[ -r "${CTL}/irq-fence" && "$has_irq_fence" -eq 1 && "$gpu_bringup_active" -eq 0 && "$has_surf_gpu" -eq 1 ]]; then
    irq_req=""
    read -r irq_req < "${CTL}/irq-fence" || true
    case "$irq_req" in
      0)
        if [[ "$last_irq_fence" != "0" || "$woke" -eq 1 ]]; then
          sysctl -w debug.phx_irq_fence=0 >/dev/null 2>&1 || true
          last_irq_fence="0"
        fi
        ;;
      1)
        irq_need=0
        if [[ "$last_irq_fence" != "1" || "$woke" -eq 1 ]]; then
          irq_need=1
        elif [[ $((tick % 5)) -eq 0 ]]; then
          irq_chk="$(sysctl -n debug.phx_irq_stat 2>/dev/null || true)"
          if [[ "$irq_chk" == *"cp_r0=0x0"* || "$irq_chk" == *"cp_me1=0x0"* ]]; then
            # Only retry once GC/queues are live (avoid slamming GC while still unpowered)
            pm_up="$(sysctl -n debug.phx_pm_updates 2>/dev/null || echo 0)"
            [[ "$pm_up" =~ ^[0-9]+$ && "$pm_up" -gt 0 ]] && irq_need=1
          fi
        fi
        if [[ "$irq_need" -eq 1 ]]; then
          sysctl -w debug.phx_irq_fence=1 >/dev/null 2>&1 || true
          last_irq_fence="1"
        fi
        ;;
    esac
  fi

  # ---- 12. AMD RSMU ALIB Power Profile Sync (PhxS0ix v21.5+: Battery 28W/0x12, preserve pristine BIOS AC state) ----
  # PhxS0ix v21.5 applies the 28W/0x12 profile on Battery cold-boot (+2.5s) while leaving AC cold-boot at BIOS's
  # pristine 54W SMU state (dc_dirty=0, avoiding post-S0i3 AC wake lockups). Here we sync AC<->Battery hot-plug
  # transitions and post-S0i3 Battery wakes AFTER an >=8s settle delay; pure AC boots/wakes skip RSMU completely.
  # Kill-switch: ctl/rsmu-auto = 0.
  if [[ "$has_rsmu" -eq 1 && "$gpu_bringup_active" -eq 0 ]]; then
    rsmu_req="auto"
    if [[ -r "${CTL}/rsmu-auto" ]]; then
      read -r rsmu_req < "${CTL}/rsmu-auto" || true
    fi
    case "$rsmu_req" in
      0|off) rsmu_target="off" ;;
      ac)    rsmu_target="ac" ;;
      dc)    rsmu_target="dc" ;;
      *)     rsmu_target="auto:${src}" ;;
    esac
    cur_sleeps="$top_sleeps"
    if [[ -n "$last_rsmu_sleeps" && "$cur_sleeps" != "$last_rsmu_sleeps" ]]; then
      if [[ "$rsmu_target" != "auto:ac" ]]; then
        [[ "$rsmu_wake_defer" -lt 4 ]] && rsmu_wake_defer=4
        rsmu_pending=1
      fi
    fi
    last_rsmu_sleeps="$cur_sleeps"
    if [[ "$rsmu_target" == "off" ]]; then
      last_rsmu="off"
      rsmu_pending=0
      rsmu_wake_defer=0
    elif [[ "$rsmu_wake_defer" -gt 0 ]]; then
      rsmu_wake_defer=$((rsmu_wake_defer - 1))
    else
      # 2027-01-01 (Xingyao14): EC/ACPI THMM/ALIB 会在开机后把限值改写回 Balance 档；改为
      # AC/DC 任何电源档都每 30 tick (~60s) 全量重申 profile+54W+tier，自愈任何被盖写的状态。
      if [[ $((tick % 30)) -eq 0 ]]; then
        rsmu_pending=1
      fi
      # 邮箱忙风暴（EC/ALIB 争用）退避：连续失败 3 次后冷却 10 tick 再试，避免 2s 一次狂打。
      if [[ "$rsmu_cool" -gt 0 ]]; then
        rsmu_cool=$((rsmu_cool - 1))
        rsmu_pending=0
      fi
    fi
    # ---- 12b. Software Power Wall 6-15W free slider (ctl/power-tier; Xingyao14) ----
    # ctl/power-tier = "off" (default) or an integer 6..15 (watts). Independent dimension: it only
    # programs the RSMU wall (STAPM/SlowPPT/FastPPT/tau/P3T derived continuously from W), never
    # touches CLPC/boost/e-core/GPU/refresh, so it can be layered over any preset without conflict.
    tier_req=""
    if [[ -r "${CTL}/power-tier" ]]; then
      read -r tier_req < "${CTL}/power-tier" || true
    fi
    tier_req="${tier_req//[[:space:]]/}"
    if [[ "$tier_req" =~ ^[0-9]+$ ]] && (( tier_req >= 6 && tier_req <= 15 )); then
      :
    else
      tier_req=""
    fi
    if [[ "$tier_req" != "$last_tier" ]]; then
      rsmu_pending=1
    fi
    if [[ "$rsmu_target" != "off" && "$rsmu_wake_defer" -eq 0 && ( "$rsmu_target" != "$last_rsmu" || "$rsmu_pending" -eq 1 ) ]]; then
      # Kernel PhxS0ix v21.5+ is a pure no-op (zero SMN/RSMU I/O) on auto:ac when dc_dirty==0,
      # while still restoring 54W AC if the machine booted on Battery (dc_dirty==1) and hot-plugged AC.
      case "$rsmu_target" in
        ac|auto:ac) rsmu_arg="ac" ;;   # 2027-01-01: on AC always force 54W profile (auto:ac skipped restore after battery->AC hotplug, leaving CPU throttled at 1.3-2GHz)
        dc|auto:dc|auto:batt) rsmu_arg="dc" ;;   # 2027-01-03: src is "batt" (not dc) so auto:batt fell to "auto"; EC ERAX mmap unavailable on Xingyao14 -> mode 0 no-op (returns -10, sysctl still rc=0!) so DC profile never re-applied after a tier wall. Explicit "dc" uses kernel mode 2 without EC read.
        *)  rsmu_arg="auto" ;;
      esac
      if sysctl -w "debug.phxs0ix_rsmu_send=${rsmu_arg}" >/dev/null 2>&1; then
        last_rsmu="$rsmu_target"
        rsmu_pending=0
        # 2027-01-01 (Xingyao14): profile 的末尾 0x11 电源源通知会让 ALIB 重新套 EC ITS0 档
        # (SPPT 35000)，把包功耗钳回 ~35W；GPU race 突发时 CPU 被挤到 1.4GHz。通知之后再
        # 原样下发 54W STAPM/SlowPPT/FastPPT 覆盖。
        if [[ "$rsmu_arg" == "ac" ]]; then
          # 完整恢复 AC 54W 默认墙 + tau/P3T（滑块墙改过 0x18/0x20，关闭滑块时必须回到内核 profile 默认值）
          for _tp in "0x14 54000" "0x16 54000" "0x15 54000" "0x18 50" "0x17 5" "0x20 150000"; do
            sysctl -w "debug.phxs0ix_rsmu_send=$_tp" >/dev/null 2>&1 || true
          done
        fi
        # 功耗墙最后下发：自由滑块 6..15W，W 连续推导 STAPM/SlowPPT/FastPPT/tau/P3T。
        # 锚点沿用原实测档位（6/8/10/15 与旧五档数值一致，中间整数线性插值）：
        #   W<=10: STAPM=SlowPPT=W, FastPPT=8000+(W-6)*1000, tau=40, P3T=W*4000
        #   W>10 : STAPM=W, SlowPPT=10000+(W-10)*3000, FastPPT=12000+(W-10)*3600, tau=28, P3T=10000+(W-10)*22000
        if [[ -n "$tier_req" ]]; then
          _tw="$tier_req"
          t14=$(( _tw * 1000 ))
          t17=5
          if (( _tw <= 10 )); then
            t16=$(( _tw * 1000 ))
            t15=$(( 8000 + (_tw - 6) * 1000 ))
            t18=40
            t20=$(( _tw * 4000 ))
          else
            t16=$(( 10000 + (_tw - 10) * 3000 ))
            t15=$(( 12000 + (_tw - 10) * 3600 ))
            t18=28
            t20=$(( 10000 + (_tw - 10) * 22000 ))
          fi
          for _tp in "0x14 $t14" "0x16 $t16" "0x15 $t15" "0x18 $t18" "0x17 $t17" "0x20 $t20"; do
            sysctl -w "debug.phxs0ix_rsmu_send=$_tp" >/dev/null 2>&1 || true
          done
          last_tier="$tier_req"
        else
          last_tier=""
        fi
      else
        rsmu_pending=1
        rsmu_fail=$((rsmu_fail + 1))
        if [[ "$rsmu_fail" -ge 3 ]]; then rsmu_cool=10; rsmu_fail=0; fi
      fi
    fi
  fi

  # ---- 12c. 功耗墙真实限值检测（Fn+X / EC / ALIB / 任何来源）----
  # 直接读 SMU metrics 表的 StapmOpnLimit（真实生效的 STAPM 配置墙；PhxBringup E2A0650D 新增
  # debug.phx_pm_stapm_opn_mw）。与期望值（tier 或 AC 54W / DC 28W profile）偏差 >2000mW ->
  # 视为被改档（Fn+X/EC/ALIB）-> 立即重申我们的墙 + 记录 ctl/fnx-detected。
  if [[ "$has_rsmu" -eq 1 && "$gpu_bringup_active" -eq 0 && $((tick % 5)) -eq 0 ]]; then
    _opn="$(sysctl -n debug.phx_pm_stapm_opn_mw 2>/dev/null || echo 0)"
    if [[ "$_opn" =~ ^[0-9]+$ && "$_opn" -gt 0 ]]; then
      _tier_now=""
      if [[ -r "${CTL}/power-tier" ]]; then read -r _tier_now < "${CTL}/power-tier" || true; fi
      _tier_now="${_tier_now//[[:space:]]/}"
      if [[ "$_tier_now" =~ ^[0-9]+$ ]] && (( _tier_now >= 6 && _tier_now <= 15 )); then
        _exp=$(( _tier_now * 1000 ))
      else
        # 无滑块墙：期望值跟随当前 RSMU 档（AC 54W / 电池 profile 28W）；rsmu-target=off 时 daemon 不碰 RSMU，不检测
        case "$rsmu_target" in
          off) _exp=0 ;;
          dc|auto:dc|auto:batt) _exp=28000 ;;
          *) _exp=54000 ;;
        esac
      fi
      if [[ "$_exp" -gt 0 ]]; then
      _diff=$(( _opn > _exp ? _opn - _exp : _exp - _opn ))
      if [[ "$_diff" -gt 2000 && "${_opn}:${_exp}" != "$last_fnx_live" ]]; then
        last_fnx_live="${_opn}:${_exp}"
        rsmu_pending=1
        printf '%s STAPM wall drifted: opn=%dmW expected=%dmW (Fn+X/EC/ALIB) -> re-assert\n' "$(date '+%H:%M:%S')" "$_opn" "$_exp" > "${CTL}/fnx-detected" 2>/dev/null || true
      fi
      fi
    fi
  fi

  # ---- 13. One-Click Health Repair Bridge (ctl/repair, triggered by WujieBar.app) ----
  # Strict allowlist; never follow symlinks inside user-owned ctl/.
  if [[ -f "${CTL}/repair" && ! -L "${CTL}/repair" ]]; then
    repair_cmd=""
    read -r repair_cmd _ < "${CTL}/repair" || true
    rm -f "${CTL}/repair" 2>/dev/null || true
    case "$repair_cmd" in
      repair-all)
        # 1) Restore VCN 4.0.2 if offline or hardware-stuck (stuck 1) and not intentionally paused
        cur_vcn_now="$(sysctl -n debug.phxvcn 2>/dev/null || echo 0)"
        cur_vcn_stat="$(sysctl -n debug.phxvcn_stat 2>/dev/null || true)"
        if [[ ! -e "${G}/vcnup/off" ]]; then
          if [[ "$cur_vcn_stat" == *"stuck 1"* && -x "${G}/vcnup/recover_vcn.sh" ]]; then
            bash "${G}/vcnup/recover_vcn.sh" >/dev/null 2>&1 || true
          elif [[ "$cur_vcn_now" != "1" && -x "${G}/vcnup/vcn_up.sh" ]]; then
            sysctl -w debug.phx_pm_gfxoff=0 >/dev/null 2>&1 || true
            "${G}/vcnup/vcn_up.sh" --run >/dev/null 2>&1 || true
            [[ ! -e "${G}/gfxoff-off" ]] && sysctl -w debug.phx_pm_gfxoff=1 >/dev/null 2>&1 || true
          fi
        fi
        # 2) Restore HEVC/AV1 capability sysctls (respecting kill-switches)
        if [[ ! -e /Library/GPUBundles/phxva-off ]]; then
          sysctl -w debug.phx_hevc_boardid=1 >/dev/null 2>&1 || true
          if [[ "$av1_boot_off" -eq 0 && ! -e "${G}/av1-hw-off" && ! -e /Library/GPUBundles/phxav1-off ]]; then
            sysctl -w debug.phx_av1_cap=1 >/dev/null 2>&1 || true
          fi
        fi
        # 3) Restore DCN zero-copy if zero hardware faults and not disabled
        zc_f_now="$(sysctl -n debug.phxfb_zc_faults 2>/dev/null || echo 0)"
        if [[ "$zc_f_now" == "0" && ! -e "${G}/zerocopy-off" && "$zc_boot_ready" -eq 1 && "$gpu_bringup_active" -eq 0 ]]; then
          sysctl -w debug.phxfb_zerocopy=1 >/dev/null 2>&1 || true
        fi
        # 4) Recycle stale video/Safari GPU XPC helpers (never touches WindowServer or Safari tabs)
        killall com.apple.WebKit.GPU VTDecoderXPCService VTEncoderXPCService 2>/dev/null || true
        # 5) If iconservicesagent is still mapping a stale .old Metal bundle, refresh it cleanly
        for ipid in $(pgrep -x iconservicesagent 2>/dev/null || true); do
          if lsof -p "$ipid" 2>/dev/null | grep -q "NVMTLDriver\.bundle\.old\."; then
            rm -rf /Library/Caches/com.apple.iconservices.store 2>/dev/null || true
            killall -9 iconservicesagent iconservicesd com.apple.dock.extra Dock 2>/dev/null || true
            break
          fi
        done
        write_atomic "${CTL}/repair-status" "ok $(date '+%H:%M:%S') repair-all" 644
        ;;
      repair-vcn)
        cur_vcn_now="$(sysctl -n debug.phxvcn 2>/dev/null || echo 0)"
        cur_vcn_stat="$(sysctl -n debug.phxvcn_stat 2>/dev/null || true)"
        if [[ ! -e "${G}/vcnup/off" ]]; then
          if [[ "$cur_vcn_stat" == *"stuck 1"* && -x "${G}/vcnup/recover_vcn.sh" ]]; then
            bash "${G}/vcnup/recover_vcn.sh" >/dev/null 2>&1 || true
          elif [[ "$cur_vcn_now" != "1" && -x "${G}/vcnup/vcn_up.sh" ]]; then
            sysctl -w debug.phx_pm_gfxoff=0 >/dev/null 2>&1 || true
            "${G}/vcnup/vcn_up.sh" --run >/dev/null 2>&1 || true
            [[ ! -e "${G}/gfxoff-off" ]] && sysctl -w debug.phx_pm_gfxoff=1 >/dev/null 2>&1 || true
          fi
        fi
        if [[ ! -e /Library/GPUBundles/phxva-off ]]; then
          sysctl -w debug.phx_hevc_boardid=1 >/dev/null 2>&1 || true
          if [[ "$av1_boot_off" -eq 0 && ! -e "${G}/av1-hw-off" && ! -e /Library/GPUBundles/phxav1-off ]]; then
            sysctl -w debug.phx_av1_cap=1 >/dev/null 2>&1 || true
          fi
        fi
        killall com.apple.WebKit.GPU VTDecoderXPCService VTEncoderXPCService 2>/dev/null || true
        write_atomic "${CTL}/repair-status" "ok $(date '+%H:%M:%S') repair-vcn" 644
        ;;
      repair-icons)
        rm -rf /Library/Caches/com.apple.iconservices.store 2>/dev/null || true
        find /var/folders -maxdepth 4 \( -name "com.apple.iconservices" -o -name "com.apple.dock.iconcache" \) \
          -exec rm -rf {} + 2>/dev/null || true
        killall -9 iconservicesagent iconservicesd com.apple.dock.extra Dock 2>/dev/null || true
        write_atomic "${CTL}/repair-status" "ok $(date '+%H:%M:%S') repair-icons" 644
        ;;
      repair-wifi)
        /usr/sbin/networksetup -setairportpower en0 on >/dev/null 2>&1 || true
        ifconfig awdl0 up >/dev/null 2>&1 || true
        write_atomic "${CTL}/repair-status" "ok $(date '+%H:%M:%S') repair-wifi" 644
        ;;
    esac
  fi

  # ---- 13b. External Display HDMI DDC/CI Brightness Bridge (ctl/ext-brightness, WujieBar.app) ----
  # Strict allowlist: integer 0..100 or "read". Invokes root ddcbb vcp 0x10 safely without password prompts.
  if [[ -f "${CTL}/ext-brightness" && ! -L "${CTL}/ext-brightness" && -x "${G}/hdmi/ddcbb" ]]; then
    ddc_req=""
    read -r ddc_req _ < "${CTL}/ext-brightness" || true
    rm -f "${CTL}/ext-brightness" 2>/dev/null || true
    if [[ "$ddc_req" == "read" ]]; then
      ddc_out="$("${G}/hdmi/ddcbb" vcp 0x10 2>/dev/null || true)"
      if [[ "$ddc_out" =~ vcp\ 0x10\ =\ ([0-9]+)\ max\ ([0-9]+) ]]; then
        write_atomic "${CTL}/ext-brightness-state" "${BASH_REMATCH[1]}/${BASH_REMATCH[2]}" 644
        chown "${CTL_OWNER}:staff" "${CTL}/ext-brightness-state" 2>/dev/null || true
      else
        write_atomic "${CTL}/ext-brightness-state" "na" 644
        chown "${CTL_OWNER}:staff" "${CTL}/ext-brightness-state" 2>/dev/null || true
      fi
    elif [[ "$ddc_req" =~ ^[0-9]+$ && "$ddc_req" -le 100 ]]; then
      if "${G}/hdmi/ddcbb" vcp 0x10 "$ddc_req" >/dev/null 2>&1; then
        write_atomic "${CTL}/ext-brightness-state" "${ddc_req}/100" 644
        chown "${CTL_OWNER}:staff" "${CTL}/ext-brightness-state" 2>/dev/null || true
      else
        write_atomic "${CTL}/ext-brightness-state" "err" 644
        chown "${CTL_OWNER}:staff" "${CTL}/ext-brightness-state" 2>/dev/null || true
      fi
    fi
  fi

  # ---- 13c. Thermal Closed-Loop Feed for PhxS0ix v22.2+ CLPC (zero extra fork/MMIO, every ~8s) ----
  if [[ "$has_therm_clpc" -eq 1 && $((tick % 4)) -eq 0 && "$woke" -eq 0 ]]; then
    if [[ "$soc_t_raw" =~ ^[0-9]+$ && "$soc_t_raw" -gt 0 ]]; then
      soc_tc=$((soc_t_raw / 100))
      # Only update kernel scalar when crossing a 2 degC hysteresis band
      if [[ -z "$last_therm_c" || $((soc_tc - last_therm_c)) -ge 2 || $((last_therm_c - soc_tc)) -ge 2 ]]; then
        sysctl -w "debug.phxs0ix_clpc_therm_c=${soc_tc}" >/dev/null 2>&1 || true
        last_therm_c="$soc_tc"
      fi
    fi
  fi

  # ---- 14. Zero-MMIO GPU Hang Flight Recorder ----
  # Polls ONLY debug.phx_hang_stat (pure RAM read, ZERO GC MMIO!) on healthy ticks (already batched above).
  # NEVER poll debug.phx_ring_diag every 2s on a running CP: reading stateful CP debug FIFOs
  # (CP_ME_HEADER_DUMP / CP_PFP_HEADER_DUMP) & HQD regs during active GFX/GFXOFF transitions
  # risks CP bus wedges. Only snapshot debug.phx_ring_diag / irq / vcn / gcfault when kills increments.
  if [[ "$woke" -eq 0 ]]; then
    if [[ -n "$fr_hang" ]]; then
      fr_kills="${fr_hang#kills=}"
      fr_kills="${fr_kills%% *}"
      [[ "$fr_kills" =~ ^[0-9]+$ ]] || fr_kills=0
      fr_reason=""
      if [[ -n "$last_hang_kills" && "$fr_kills" -gt "$last_hang_kills" ]]; then
        fr_reason="kills:${last_hang_kills}->${fr_kills}"
      fi
      last_hang_kills="$fr_kills"
      if [[ -n "$fr_reason" && $((now_ts - last_flight_ts)) -ge 2 ]]; then
        last_flight_ts="$now_ts"
        if [[ -f "$FLIGHT_LOG" ]]; then
          fr_sz="$(stat -f '%z' "$FLIGHT_LOG" 2>/dev/null || echo 0)"
          [[ "$fr_sz" -gt 262144 ]] && mv -f "$FLIGHT_LOG" "${FLIGHT_LOG}.1" 2>/dev/null || true
        fi
        fr_ring="$(sysctl -n debug.phx_ring_diag 2>/dev/null || true)"
        fr_irq="$(sysctl -n debug.phx_irq_stat 2>/dev/null || true)"
        fr_vcn="$(sysctl -n debug.phxvcn_stat 2>/dev/null || true)"
        fr_fault="(skipped:gc_awake=0)"
        [[ "$fr_ring" == *"gc_awake=1"* ]] && fr_fault="$(sysctl -n debug.phx_gcfault_stat 2>/dev/null || true)"
        {
          printf '=== [%s] FLIGHT_RECORDER reason=%s src=%s ===\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$fr_reason" "$src"
          printf 'hang:  %s\n' "$fr_hang"
          printf 'ring:  %s\n' "$fr_ring"
          printf 'irq:   %s\n' "$fr_irq"
          printf 'vcn:   %s\n' "$fr_vcn"
          printf 'fault: %s\n' "$fr_fault"
        } >> "$FLIGHT_LOG" 2>/dev/null || true
        sync 2>/dev/null || true
      fi
    fi

    # ---- 14b. VCN 4.0.2 Stuck-VCPU Watchdog & Rate-Limited Auto-Recovery ----
    # Polls debug.phxvcn_stat every ~6s (VCN-only, NEVER wakes GC/GFXOFF).
    # Requires 2 consecutive stuck=1 polls (>=6s) and 120s cooldown before calling recover_vcn.sh.
    if [[ $((tick % 3)) -eq 0 && ! -e "${G}/vcnup/off" && -x "${G}/vcnup/recover_vcn.sh" ]]; then
      wd_vcn="$(sysctl -n debug.phxvcn_stat 2>/dev/null || true)"
      if [[ "$wd_vcn" == "vcn 1 stuck 1 "* ]]; then
        vcn_stuck_streak=$((vcn_stuck_streak + 1))
        if [[ "$vcn_stuck_streak" -ge 2 && $((now_ts - last_vcn_recover_ts)) -ge 120 ]]; then
          last_vcn_recover_ts="$now_ts"
          vcn_stuck_streak=0
          wd_mmvm="$(sysctl -n debug.phxmmvm_stat 2>/dev/null || true)"
          {
            printf '=== [%s] FLIGHT_RECORDER reason=vcn_stuck_auto_recover src=%s ===\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$src"
            printf 'vcn:   %s\n' "$wd_vcn"
            printf 'mmvm:  %s\n' "$wd_mmvm"
          } >> "$FLIGHT_LOG" 2>/dev/null || true
          if bash "${G}/vcnup/recover_vcn.sh" >> "$FLIGHT_LOG" 2>&1; then
            write_atomic "${CTL}/repair-status" "ok $(date '+%H:%M:%S') auto-recover-vcn" 644
          else
            write_atomic "${CTL}/repair-status" "err $(date '+%H:%M:%S') auto-recover-vcn" 644
          fi
        fi
      else
        vcn_stuck_streak=0
      fi
    fi
  fi

  if [[ $((tick % 6)) -eq 0 || "$woke" -eq 1 ]]; then
    cur_boost="1"; cur_gfxoff="0"; cur_zc="0"; cur_vcn="0"; cur_clpc="off"
    while IFS= read -r _sl; do
      case "$_sl" in
        "debug.phx_cppc_boost: "*)  cur_boost="${_sl#debug.phx_cppc_boost: }" ;;
        "debug.phx_pm_gfxoff: "*)   cur_gfxoff="${_sl#debug.phx_pm_gfxoff: }" ;;
        "debug.phxfb_zerocopy: "*)  cur_zc="${_sl#debug.phxfb_zerocopy: }" ;;
        "debug.phxvcn: "*)          cur_vcn="${_sl#debug.phxvcn: }" ;;
        "debug.phxs0ix_clpc: "*)    cur_clpc="${_sl#debug.phxs0ix_clpc: }" ;;
      esac
    done < <(sysctl -i debug.phx_cppc_boost debug.phx_pm_gfxoff debug.phxfb_zerocopy debug.phxvcn debug.phxs0ix_clpc 2>/dev/null || true)
    new_state_str="cppc=${mode}:${epp}:${src} clpc=${cur_clpc}:${last_clpc_ac:-na} boost=${cur_boost} gfxoff=${cur_gfxoff} gpu=${last_gpucap:-auto} zc=${cur_zc} vcn=${cur_vcn} sleep=${last_sleep_mode:-s0i3}"
    if [[ "$new_state_str" != "$last_state_str" ]]; then
      write_atomic "$STATE_FILE" "$new_state_str"
      last_state_str="$new_state_str"
    fi
  fi

  tick=$((tick + 1))
  if [[ "$boot_burst" -eq 1 ]]; then
    phx_sleep 1
  else
    phx_sleep 2
  fi
done

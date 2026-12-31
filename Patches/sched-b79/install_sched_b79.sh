#!/bin/bash
# =============================================================================
# v1.3 · 内核栈升级安装脚本（星耀14 255 适配）
#   PhxBringup Build 79 (8BA4FC6A) + PhxS0ix v22.3.0 (2CAA653D)
#   + phxboot.sh / full.sh / phxcppcd.sh (上游 9cf7cda，phxcppcd 带本仓库 S0i3 opt-in 修订)
#   + NVMTLDriver v62 (B0357A13)
#
# 用法（root）:
#   sudo bash install_sched_b79.sh <upstream-repo-root> [efi-mount]
#   - <upstream-repo-root> : lhdswl/mechrevo-wujie14-macos-tahoe 的本地 clone（>= 9cf7cda，需完整
#                            含 scripts/macos/build-out/ 与 scripts/macos/runtime/）
#   - [efi-mount]          : 可选，默认 /Volumes/ESP-MAC；也支持环境变量 EFI_MOUNT / EFI_DEV
#
# 设计要点:
#   - 只改 EFI 的 2 个 kext + config.plist 的 1 条 Kernel:Add（幂等），不动 SMBIOS/其他条目
#   - 保留本机自编 PhxAccel v1.2（B36D8116，含 switchPanelToNative120 / DPCD 亮度），
#     不替换为上游 73BAA08D（缺本机 120Hz 逻辑）
#   - 不动 ctl/gpu-cap（本机保持 eco）、ctl/zerocopy、ctl/vcn；只写 clpc/choose-cpu/cppc-mode/rsmu-auto
#   - 全程备份到 /Users/Shared/gpu/backup-pre-sched-v22_3-b79-<TS>（symlink …-latest）
# =============================================================================
set -euo pipefail

U="${1:-${UPSTREAM_DIR:-}}"
S="$(cd "$(dirname "$0")" && pwd)"
G=/Users/Shared/gpu
TS="$(date +%Y%m%d-%H%M%S)"
BK="${G}/backup-pre-sched-v22_3-b79-${TS}"
LATEST="${G}/backup-pre-sched-v22_3-b79-latest"
LOG=/tmp/install-sched-b79.out

[[ ${EUID} -eq 0 ]] || { echo "ERR: 需要 root（sudo bash $0 <upstream-root>）"; exit 1; }
[[ -n "$U" && -d "$U/scripts/macos/build-out/phxs0ix" ]] || { echo "ERR: 缺少上游目录参数（含 scripts/macos/build-out/phxs0ix）：$U"; exit 1; }
U="$(cd "$U" && pwd)"

# --- EFI 挂载点 ---
EFI="${EFI_MOUNT:-/Volumes/ESP-MAC}"
if [[ ! -d "$EFI/EFI/OC" ]]; then
  DEV="${EFI_DEV:-/dev/disk0s5}"
  if diskutil info "$DEV" >/dev/null 2>&1; then
    diskutil mount "$DEV" >/dev/null 2>&1 || true
  fi
fi
[[ -d "$EFI/EFI/OC" ]] || { echo "ERR: 找不到 EFI/OC（尝试 $EFI，可用 EFI_MOUNT=... 指定）"; exit 1; }

exec > >(tee "$LOG") 2>&1

echo "=== [1/8] 备份 ($BK) ==="
mkdir -p "$BK/ctl"
cp "$EFI/EFI/OC/config.plist" "$BK/config.plist"
for k in PhxBringup PhxS0ix; do
  [[ -d "$EFI/EFI/OC/Kexts/$k.kext" ]] && ditto "$EFI/EFI/OC/Kexts/$k.kext" "$BK/$k.kext"
done
for f in phxcppcd.sh phxboot.sh full.sh; do
  [[ -f "$G/$f" ]] && cp -p "$G/$f" "$BK/$f"
done
cp -p "$G"/ctl/* "$BK/ctl/" 2>/dev/null || true
NATIVE=/System/Library/CoreServices/CoreTypes.bundle/Contents/Library/PhxGPU/Native/NVMTLDriver.bundle
[[ -d "$NATIVE" ]] && ditto "$NATIVE" "$BK/NVMTLDriver-prev.bundle"
ln -sfn "$BK" "$LATEST"
echo "  backup dir: $BK"

echo "=== [2/8] 预检上游产物 ==="
for k in PhxBringup PhxS0ix; do
  codesign --verify --strict "$U/scripts/macos/build-out/phxs0ix/$k.kext"
done
BR_UUID="$(dwarfdump --uuid "$U/scripts/macos/build-out/phxs0ix/PhxBringup.kext/Contents/MacOS/PhxBringup" | awk '{print $2}')"
S0_UUID="$(dwarfdump --uuid "$U/scripts/macos/build-out/phxs0ix/PhxS0ix.kext/Contents/MacOS/PhxS0ix" | awk '{print $2}')"
NV_UUID="$(dwarfdump --uuid "$U/scripts/macos/build-out/native-metal/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver" | awk '{print $2}')"
echo "  src PhxBringup=$BR_UUID PhxS0ix=$S0_UUID NVMTL=$NV_UUID"
[[ "$BR_UUID" == 8BA4FC6A-* ]] || { echo "ERR: PhxBringup UUID 非 B79（8BA4FC6A…），上游目录版本不对"; exit 1; }
[[ "$S0_UUID" == 2CAA653D-* ]] || { echo "ERR: PhxS0ix UUID 非 v22.3.0（2CAA653D…）"; exit 1; }
[[ "$NV_UUID" == B0357A13-* ]] || { echo "NOTE: NVMTL 不是 v62（B0357A13…），继续但请确认上游版本"; }
bash -n "$S/phxcppcd.sh"
bash -n "$U/scripts/macos/runtime/phxboot.sh"
bash -n "$U/scripts/macos/runtime/full.sh"

echo "=== [3/8] 安装 EFI kext (PhxBringup B79 + PhxS0ix v22.3.0) ==="
for k in PhxBringup PhxS0ix; do
  dst="$EFI/EFI/OC/Kexts/$k.kext"
  rm -rf "$dst.new"
  ditto "$U/scripts/macos/build-out/phxs0ix/$k.kext" "$dst.new"
  rm -rf "$dst"
  mv "$dst.new" "$dst"
done
dst_uuid() { dwarfdump --uuid "$1/Contents/MacOS/$(basename "$1" .kext)" | awk '{print $2}'; }
[[ "$(dst_uuid "$EFI/EFI/OC/Kexts/PhxBringup.kext")" == "$BR_UUID" ]] || { echo "ERR: PhxBringup 写入校验失败"; exit 1; }
[[ "$(dst_uuid "$EFI/EFI/OC/Kexts/PhxS0ix.kext")" == "$S0_UUID" ]] || { echo "ERR: PhxS0ix 写入校验失败"; exit 1; }
echo "  EFI kexts OK"

echo "=== [4/8] 更新 config.plist（仅新增 PhxS0ix.kext Kernel:Add，幂等） ==="
if grep -q '<string>PhxS0ix.kext</string>' "$EFI/EFI/OC/config.plist"; then
  echo "  已包含 PhxS0ix.kext 条目，跳过"
else
  cp "$EFI/EFI/OC/config.plist" /tmp/config.plist.pre-s0ix
  python3 - "$EFI/EFI/OC/config.plist" <<'PY'
import sys
p = sys.argv[1]
src = open(p).read()
marker = "\t\t\t\t<key>BundlePath</key>\n\t\t\t\t<string>PhxCPPC.kext</string>"
if marker not in src:
    raise SystemExit("ERR: config.plist 里找不到 PhxCPPC.kext 条目")
i = src.index(marker)
j = src.index("\t\t\t</dict>\n", i) + len("\t\t\t</dict>\n")
entry = (
"\t\t\t<dict>\n"
"\t\t\t\t<key>Arch</key>\n\t\t\t\t<string>x86_64</string>\n"
"\t\t\t\t<key>BundlePath</key>\n\t\t\t\t<string>PhxS0ix.kext</string>\n"
"\t\t\t\t<key>Comment</key>\n\t\t\t\t<string>PhxS0ix 22.3.0 (White-Mac Scheduler 2.0: PhxCLPC + pmChooseCPU; v1.3)</string>\n"
"\t\t\t\t<key>Enabled</key>\n\t\t\t\t<true/>\n"
"\t\t\t\t<key>ExecutablePath</key>\n\t\t\t\t<string>Contents/MacOS/PhxS0ix</string>\n"
"\t\t\t\t<key>MaxKernel</key>\n\t\t\t\t<string></string>\n"
"\t\t\t\t<key>MinKernel</key>\n\t\t\t\t<string></string>\n"
"\t\t\t\t<key>PlistPath</key>\n\t\t\t\t<string>Contents/Info.plist</string>\n"
"\t\t\t</dict>\n"
)
open(p, "w").write(src[:j] + entry + src[j:])
print("  inserted PhxS0ix.kext after PhxCPPC.kext")
PY
  plutil -lint "$EFI/EFI/OC/config.plist" || { cp /tmp/config.plist.pre-s0ix "$EFI/EFI/OC/config.plist"; echo "ERR: config.plist 校验失败，已还原"; exit 1; }
fi

echo "=== [5/8] 安装运行时脚本（phxcppcd.sh = 上游 9cf7cda + 本仓库 S0i3 opt-in 修订） ==="
install -m 0755 -o root -g wheel "$S/phxcppcd.sh" "$G/phxcppcd.sh"
install -m 0755 -o root -g wheel "$U/scripts/macos/runtime/phxboot.sh" "$G/phxboot.sh"
install -m 0755 -o root -g wheel "$U/scripts/macos/runtime/full.sh" "$G/full.sh"
echo "  installed phxcppcd.sh / phxboot.sh / full.sh"

echo "=== [6/8] 写入 ctl（启用 CLPC + pmChooseCPU；不动 gpu-cap/zerocopy/vcn） ==="
OWNER="$(stat -f '%Su' /dev/console 2>/dev/null || echo mike)"
[[ -z "$OWNER" || "$OWNER" == root ]] && OWNER=mike
write_ctl() { local f="$1" v="$2"; printf '%s\n' "$v" > "$G/ctl/$f"; chown "$OWNER:staff" "$G/ctl/$f" 2>/dev/null || true; chmod 644 "$G/ctl/$f"; }
write_ctl cppc-mode "auto"
write_ctl clpc "auto"
write_ctl choose-cpu "auto"
write_ctl rsmu-auto "0"
if [[ ! -f "$G/ctl/irq-fence" ]]; then write_ctl irq-fence "1"; fi
for f in cppc-mode cppc-boost gfxoff gpu-cap zerocopy vcn clpc choose-cpu rsmu-auto irq-fence; do printf "  ctl/%s = %s\n" "$f" "$(cat "$G/ctl/$f" 2>/dev/null || true)"; done

echo "=== [7/8] 升级 PhxNativeMetal (switch_metal_driver.sh --upgrade-ws) ==="
bash "$U/scripts/macos/switch_metal_driver.sh" --upgrade-ws
echo "  active link: $(readlink /Library/GPUBundles/NVMTLDriver.bundle)"
echo "  active UUID: $(dwarfdump --uuid /Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver | awk '{print $2}')"
touch "$G/phx-native-windowserver"

echo "=== [8/8] 重启 local.phxcppcd 并采集状态 ==="
launchctl kickstart -k system/local.phxcppcd || true
sleep 4
sync
launchctl print system/local.phxcppcd 2>&1 | grep -E "state =|last exit|pid =" | head -5 || true
tail -15 /var/log/phxcppcd.log 2>/dev/null || true
sysctl debug.phx_pm_mode debug.phx_pm_gfx_max debug.phx_cppc_epp debug.phx_cppc_boost debug.phxfb_zerocopy debug.phx_irq_fence debug.phx_irq_fallback_us 2>&1 || true
echo "=== PASS: install done at $(date '+%F %T')；请重启后运行 verify_after_boot.sh ==="

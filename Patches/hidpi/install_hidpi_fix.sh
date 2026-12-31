#!/bin/bash
# 星耀14 255（无界 14 / 780M）内屏 300x190 mm HiDPI 修复 —— 一键安装（需要 root）
#
# 做四件事：
#   1. 安装新的 PhxAccel.kext（repository 的 Components/PhxAccel.kext：imageWidth/Height=300x190mm、
#      kDisplayModeNativeFlag、快速 OTG0 刷新率测量、PhxFBPanelDimsMM）
#   2. 安装 /Library/Displays/.../DisplayVendorID-756e6b6e/DisplayProductID-717 覆盖
#      （300x190 mm、target-default-ppmm=9.6、2880x1800）
#   3. 清理 WindowServer plist 里残留的 1x 2880x1800 单屏条目
#   4. OpenCore config.plist 的 UEFI.Output.UIScale 0 -> 2（开机 Apple logo 阶段就按 2x 绘制）
# 最后调用 /Users/Shared/gpu/kinst.sh 重建 AuxKC，重启生效。
#
# 用法：
#   osascript -e 'do shell script "bash <仓库>/Patches/hidpi/install_hidpi_fix.sh > /Users/Shared/hidpi-fix.log 2>&1" with administrator privileges'
#   或 sudo bash Patches/hidpi/install_hidpi_fix.sh
# 可选环境变量：ESP_DEV（默认 /dev/disk0s5）、ESP_MOUNT（默认自动探测）
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin

P="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$P/../.." && pwd)"
SRC_KEXT="$REPO/Components/PhxAccel.kext"
OVERRIDE="$P/DisplayProductID-717"
ESP_DEV="${ESP_DEV:-/dev/disk0s5}"
TS="$(date +%Y%m%d-%H%M%S)"
BK="/Users/Shared/gpu/backup-pre-hidpi-${TS}"

log() { echo "[$(date +%H:%M:%S)] $*"; }
[ "$(id -u)" = 0 ] || { echo "ERROR: 需要 root（用 sudo 或 osascript ... with administrator privileges）"; exit 1; }
[ -d "$SRC_KEXT" ] || { echo "ERROR: 找不到 $SRC_KEXT"; exit 1; }
[ -f "$OVERRIDE" ] || { echo "ERROR: 找不到 $OVERRIDE"; exit 1; }

CUSER="$(stat -f %Su /dev/console 2>/dev/null || echo mike)"
CHOME="$(dscl . -read "/Users/${CUSER}" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
[ -n "$CHOME" ] || CHOME="/Users/${CUSER}"

log "== backup -> ${BK}"
mkdir -p "${BK}"
ditto /Library/Extensions/PhxAccel.kext "${BK}/PhxAccel.kext.old"
cp -p /Library/KernelCollections/AuxiliaryKernelExtensions.kc "${BK}/AuxiliaryKernelExtensions.kc.old" 2>/dev/null || true
cp -p /Library/Preferences/com.apple.windowserver.plist "${BK}/windowserver-library.plist"
for f in "${CHOME}"/Library/Preferences/ByHost/com.apple.windowserver.*.plist; do
  [ -f "$f" ] && cp -p "$f" "${BK}/"
done
OVR="/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-756e6b6e/DisplayProductID-717"
[ -f "$OVR" ] && cp -p "$OVR" "${BK}/DisplayProductID-717.old"
ln -sfn "${BK}" /Users/Shared/gpu/backup-pre-hidpi-latest

log "== [1/5] install PhxAccel.kext (300x190mm dims + NativeFlag + fast refresh probe)"
rm -rf /Library/Extensions/.PhxAccel.kext.new
ditto "${SRC_KEXT}" /Library/Extensions/.PhxAccel.kext.new
chown -R root:wheel /Library/Extensions/.PhxAccel.kext.new
codesign --verify --strict /Library/Extensions/.PhxAccel.kext.new || {
  log "   WARN: 仓库 kext 签名校验失败，重新 ad-hoc 签名"
  codesign --force --sign - /Library/Extensions/.PhxAccel.kext.new
}
rm -rf /Library/Extensions/PhxAccel.kext
mv /Library/Extensions/.PhxAccel.kext.new /Library/Extensions/PhxAccel.kext
dwarfdump --uuid /Library/Extensions/PhxAccel.kext/Contents/MacOS/PhxAccel | head -1
strings -a /Library/Extensions/PhxAccel.kext/Contents/MacOS/PhxAccel | grep -q PhxFBPanelDimsMM || {
  log "   ERROR: 新 binary 不含 PhxFBPanelDimsMM"; exit 1;
}
log "   300x190mm code present"

log "== [2/5] install DisplayProductID-717 override (300x190 mm, target-default-ppmm 9.6)"
mkdir -p "$(dirname "${OVR}")"
install -m 0644 -o root -g wheel "${OVERRIDE}" "${OVR}"
plutil -lint "${OVR}"
/usr/bin/defaults write /Library/Preferences/com.apple.windowserver DisplayResolutionEnabled -bool true

log "== [3/5] clean stale 1x 2880x1800 single-display entries from WindowServer plists"
/usr/bin/python3 - "${CHOME}" <<'PY'
import glob, os, plistlib, stat, sys
home = sys.argv[1]
targets = [("/Library/Preferences/com.apple.windowserver.plist", "DisplayAnyUserSets")]
targets += [(p, "DisplaySets") for p in sorted(glob.glob(home + "/Library/Preferences/ByHost/com.apple.windowserver.*.plist"))]
for path, key in targets:
    if not os.path.exists(path):
        print("  skip (missing)", path); continue
    st = os.stat(path)
    raw = open(path, "rb").read()
    fmt = plistlib.FMT_BINARY if raw[:6] == b"bplist" else plistlib.FMT_XML
    data = plistlib.loads(raw)
    sets = data.get(key)
    if not isinstance(sets, list):
        print("  skip (no key)", path); continue
    cleaned, removed = [], 0
    for entry in sets:
        if (isinstance(entry, list) and len(entry) == 1 and isinstance(entry[0], dict)
                and entry[0].get("Width") == 2880 and entry[0].get("Resolution") == 1.0):
            removed += 1
            continue
        cleaned.append(entry)
    if removed:
        data[key] = cleaned
        open(path, "wb").write(plistlib.dumps(data, fmt=fmt))
        os.chown(path, st.st_uid, st.st_gid)
        os.chmod(path, stat.S_IMODE(st.st_mode))
        print("  cleaned", path, "removed", removed)
    else:
        print("  already clean", path)
PY
killall cfprefsd 2>/dev/null || true

log "== [4/5] OpenCore config.plist UEFI.Output.UIScale 0 -> 2 (Apple logo 2x from boot)"
diskutil mount "${ESP_DEV}" >/dev/null 2>&1 || true
MP="$(mount | awk -v d="${ESP_DEV}" '$1==d {print $3; exit}')"
if [ -z "${MP}" ]; then
  echo "ERROR: ${ESP_DEV} 未挂载，无法修改 EFI config.plist（可用 ESP_DEV=/dev/diskN 指定）"; exit 1
fi
CFG="${MP}/EFI/OC/config.plist"
[ -f "${CFG}" ] || { echo "ERROR: 找不到 ${CFG}"; exit 1; }
cp -p "${CFG}" "${BK}/config.plist"
cp -p "${CFG}" "${CFG}.bak-prehidpi-${TS}"
before="$(plutil -extract UEFI.Output.UIScale raw "${CFG}" 2>/dev/null || echo missing)"
plutil -replace UEFI.Output.UIScale -integer 2 "${CFG}"
after="$(plutil -extract UEFI.Output.UIScale raw "${CFG}")"
plutil -lint "${CFG}" >/dev/null
sync
log "   UIScale: ${before} -> ${after}  (ESP ${ESP_DEV} @ ${MP})"
diskutil unmount "${ESP_DEV}" >/dev/null 2>&1 || true

log "== [5/5] rebuild AuxKC (kinst.sh)"
/Users/Shared/gpu/kinst.sh | tail -12

log "DONE. backup=${BK}"
log "重启后验证：system_profiler SPDisplaysDataType（UI Looks like 1440 x 900 @ 120Hz）、"
log "  log show --last boot --predicate 'eventMessage CONTAINS \"PhxFB: modes\"'（dims=300x190mm）"

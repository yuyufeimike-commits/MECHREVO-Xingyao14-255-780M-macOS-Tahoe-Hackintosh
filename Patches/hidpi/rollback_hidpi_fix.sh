#!/bin/bash
# 回滚 install_hidpi_fix.sh（需要 root）
# 从 /Users/Shared/gpu/backup-pre-hidpi-latest 恢复旧 PhxAccel.kext / AuxKC / WindowServer plist /
# DisplayProductID-717 / EFI UIScale，然后重启。
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin

BK=/Users/Shared/gpu/backup-pre-hidpi-latest
ESP_DEV="${ESP_DEV:-/dev/disk0s5}"

log() { echo "[$(date +%H:%M:%S)] $*"; }
[ "$(id -u)" = 0 ] || { echo "ERROR: 需要 root"; exit 1; }
[ -d "${BK}" ] || { echo "ERROR: 没有备份 ${BK}"; exit 1; }

CUSER="$(stat -f %Su /dev/console 2>/dev/null || echo mike)"
CHOME="$(dscl . -read "/Users/${CUSER}" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
[ -n "${CHOME}" ] || CHOME="/Users/${CUSER}"

log "== restore PhxAccel.kext"
rm -rf /Library/Extensions/PhxAccel.kext
ditto "${BK}/PhxAccel.kext.old" /Library/Extensions/PhxAccel.kext
chown -R root:wheel /Library/Extensions/PhxAccel.kext

OVR="/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-756e6b6e/DisplayProductID-717"
if [ -f "${BK}/DisplayProductID-717.old" ]; then
  cp -p "${BK}/DisplayProductID-717.old" "${OVR}"
else
  rm -f "${OVR}"
fi

log "== restore WindowServer plists"
[ -f "${BK}/windowserver-library.plist" ] && cp -p "${BK}/windowserver-library.plist" /Library/Preferences/com.apple.windowserver.plist
for f in "${BK}"/com.apple.windowserver.*.plist; do
  [ -f "$f" ] && cp -p "$f" "${CHOME}/Library/Preferences/ByHost/"
done

log "== restore AuxKC"
if [ -f "${BK}/AuxiliaryKernelExtensions.kc.old" ]; then
  cp -p "${BK}/AuxiliaryKernelExtensions.kc.old" /Library/KernelCollections/AuxiliaryKernelExtensions.kc
fi

log "== restore EFI UIScale"
OLDUI="0"
if [ -f "${BK}/config.plist" ]; then
  OLDUI="$(plutil -extract UEFI.Output.UIScale raw "${BK}/config.plist" 2>/dev/null || echo 0)"
fi
diskutil mount "${ESP_DEV}" >/dev/null 2>&1 || true
MP="$(mount | awk -v d="${ESP_DEV}" '$1==d {print $3; exit}')"
if [ -n "${MP}" ] && [ -f "${MP}/EFI/OC/config.plist" ]; then
  plutil -replace UEFI.Output.UIScale -integer "${OLDUI}" "${MP}/EFI/OC/config.plist"
  plutil -lint "${MP}/EFI/OC/config.plist" >/dev/null
  sync
  diskutil unmount "${ESP_DEV}" >/dev/null 2>&1 || true
  log "   UIScale -> ${OLDUI}"
else
  log "   WARN: ${ESP_DEV} 未挂载，UIScale 未恢复（请手动设为 ${OLDUI}）"
fi

killall cfprefsd 2>/dev/null || true
log "rolled back to ${BK}; reboot to take effect"

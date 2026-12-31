#!/bin/bash
# =============================================================================
# v1.3 · 回滚脚本：还原 install_sched_b79.sh 的改动
#   用法（root）: sudo bash rollback_sched_b79.sh [backup-dir]
#   默认 backup-dir = /Users/Shared/gpu/backup-pre-sched-v22_3-b79-latest
#   还原后需重启，才会切回旧 PhxBringup / 旧 PhxS0ix / 旧 config
# =============================================================================
set -euo pipefail
[[ ${EUID} -eq 0 ]] || { echo "ERR: 需要 root"; exit 1; }
BK="${1:-/Users/Shared/gpu/backup-pre-sched-v22_3-b79-latest}"
EFI="${EFI_MOUNT:-/Volumes/ESP-MAC}"
G=/Users/Shared/gpu
[[ -d "$BK" ]] || { echo "ERR: 找不到备份 $BK"; exit 1; }
[[ -d "$EFI/EFI/OC" ]] || { echo "ERR: 找不到 $EFI/EFI/OC"; exit 1; }

echo "=== restore EFI kexts / config from $BK ==="
for k in PhxBringup PhxS0ix; do
  if [[ -d "$BK/$k.kext" ]]; then
    rm -rf "$EFI/EFI/OC/Kexts/$k.kext"
    ditto "$BK/$k.kext" "$EFI/EFI/OC/Kexts/$k.kext"
  else
    echo "  (backup has no $k.kext — 保持现状)"
  fi
done
cp "$BK/config.plist" "$EFI/EFI/OC/config.plist"
plutil -lint "$EFI/EFI/OC/config.plist"

echo "=== restore runtime scripts ==="
for f in phxboot.sh full.sh phxcppcd.sh; do
  [[ -f "$BK/$f" ]] && cp -p "$BK/$f" "$G/$f" && chown root:wheel "$G/$f" && chmod 755 "$G/$f"
done
OWNER="$(stat -f '%Su' /dev/console 2>/dev/null || echo mike)"; [[ -z "$OWNER" || "$OWNER" == root ]] && OWNER=mike
mkdir -p "$G/ctl"
cp -p "$BK/ctl/"* "$G/ctl/" 2>/dev/null || true
for f in clpc choose-cpu irq-fence; do [[ -f "$BK/ctl/$f" ]] || rm -f "$G/ctl/$f"; done
chown -R "$OWNER:staff" "$G/ctl" 2>/dev/null || true

echo "=== restore previous NVMTLDriver bundle ==="
NATIVE=/System/Library/CoreServices/CoreTypes.bundle/Contents/Library/PhxGPU/Native
if [[ -d "$BK/NVMTLDriver-prev.bundle" ]]; then
  rm -rf "$NATIVE/NVMTLDriver.bundle"
  ditto "$BK/NVMTLDriver-prev.bundle" "$NATIVE/NVMTLDriver.bundle"
  chown -R root:wheel "$NATIVE/NVMTLDriver.bundle"
  ln -sfn "$NATIVE/NVMTLDriver.bundle" /Library/GPUBundles/NVMTLDriver.bundle
  touch "$G/phx-native-windowserver"
fi

sync
launchctl kickstart -k system/local.phxcppcd 2>/dev/null || true
echo "=== OK: rollback from $BK done；请重启使旧 EFI kexts 生效 ==="

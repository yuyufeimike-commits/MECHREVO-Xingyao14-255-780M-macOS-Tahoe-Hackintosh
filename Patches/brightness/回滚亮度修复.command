#!/bin/bash
# 回滚本次亮度修复：恢复旧版 PhxAccel (UUID C4543022...)、旧 EFI config，并移除 BrightnessKeys.kext
set -e
INNER=/tmp/rollback_brightness_fix.sh
cat > "$INNER" <<'EOS'
#!/bin/bash
set -euo pipefail
BK="/Users/Shared/gpu/backup-pre-probe-phxaccel-20261227-144449/PhxAccel.kext"
if [ ! -f "$BK/Contents/MacOS/PhxAccel" ]; then
  echo "ERROR: 找不到旧版 PhxAccel 备份: $BK"
  exit 1
fi
rm -rf /Library/Extensions/PhxAccel.kext.rollback
cp -Rp "$BK" /Library/Extensions/PhxAccel.kext.rollback
rm -rf /Library/Extensions/PhxAccel.kext
mv /Library/Extensions/PhxAccel.kext.rollback /Library/Extensions/PhxAccel.kext
chown -R root:wheel /Library/Extensions/PhxAccel.kext
codesign --verify --strict /Library/Extensions/PhxAccel.kext
/Users/Shared/gpu/kinst.sh
diskutil mount disk0s5 >/dev/null 2>&1 || true
EFI=/Volumes/ESP-MAC/EFI/OC
if [ -d "$EFI" ]; then
  if [ -f "$EFI/config.plist.bak-brkeys-20261227-144449" ]; then
    cp -p "$EFI/config.plist.bak-brkeys-20261227-144449" "$EFI/config.plist"
  else
    echo "WARN: 未找到 config 原始备份，跳过 config 还原"
  fi
  rm -rf "$EFI/Kexts/BrightnessKeys.kext"
  plutil -lint "$EFI/config.plist"
  diskutil unmount disk0s5 >/dev/null 2>&1 || true
else
  echo "WARN: ESP 未挂载，EFI 未回滚"
fi
echo "ROLLBACK_DONE: 已恢复旧 PhxAccel + 旧 config，重启后生效"
EOS
chmod +x "$INNER"
osascript -e "do shell script \"/bin/bash $INNER\" with administrator privileges"

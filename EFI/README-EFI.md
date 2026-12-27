# EFI 说明

本目录导出自本机 机械革命 星耀14 255 的 ESP-MAC（`/dev/disk0s5`）实际运行 EFI，已删除备份文件并脱敏 SMBIOS。

## ⚠️ 使用前必做

`OC/config.plist → PlatformInfo → Generic` 中的以下字段是占位符，**必须替换为你自己的值**（机型 `MacBookPro16,1`）：

| 字段 | 当前占位符 | 要求 |
|---|---|---|
| `SystemSerialNumber` | `REPLACE_WITH_GENSMBIOS_SERIAL` | GenSMBIOS 生成 |
| `MLB` | `REPLACE_WITH_GENSMBIOS_MLB` | GenSMBIOS 生成 |
| `SystemUUID` | `00000000-0000-0000-0000-000000000000` | 生成新 UUID |
| `ROM` | `11:22:33:44:55:66`（字节 11 22 33 44 55 66） | Wi-Fi 硬件 MAC（`networksetup -getmacaddress Wi-Fi`） |

`Tools/install-efi.sh` 会检测到占位符并拒绝写入；替换后运行 `plutil -lint OC/config.plist` 再安装。

## 内容

- `BOOT/BOOTx64.efi`
- `OC/OpenCore.efi`（OpenCore 1.0.8）
- `OC/ACPI/`：`SSDT-EC-USBX-LAPTOP.aml`、`SSDT-PLUG-ALT.aml`、`SSDT-PHXBKL.aml`、`SSDT-ALIB.aml`（启用）；`SSDT-ENTP/BAT/TPD0`（禁用，保留 `.aml/.dsl`）
- `OC/Drivers/`：`apfs_aligned.efi`、`HfsPlus.efi`、`OpenRuntime.efi`、`OpenCanopy.efi`、`ResetNvramEntry.efi`
- `OC/Kexts/`：25 个 kext（启用项见 [Docs/02-EFI与OpenCore说明.md](../Docs/02-EFI与OpenCore说明.md)）
  - 关键新增：`ForbiddenItlwm.kext`（25G83 本地补丁）、`BTLEAdvFixup.kext`、`BrightnessKeys.kext`、`PhxCPPC.kext`、`PhxGpioProbe.kext`、`PhxXhciKick.kext`
  - 禁用但保留：`itlwm.kext`、`IntelBTPatcher.kext`、`USBPorts.kext`
  - v1.1 已移除未启用且本机不支持的 `PhxS0ix.kext`（原文件未在 Kernel Add）
- `OC/Resources/`：Aurora/Moden26 主题（41 个 `.icns`）、Font、Audio、Label
- `OC/Tools/OpenShell.efi`

## 未包含

- `config.plist.bak-*`（历史备份，含真实三码）
- `Kexts-Backup-PreHardening/`（旧备份）
- 任何个人日志、Wi-Fi 密码、Apple ID、蓝牙地址

## 安装

```bash
# 1) 先编辑 OC/config.plist 填入自己的三码
plutil -lint EFI/OC/config.plist
# 2) 写入 ESP（默认 /dev/disk0s5，自动备份到 /Users/Shared/gpu/backup-efi-*）
sudo bash Tools/install-efi.sh /dev/disk0s5
```

`PhxAccel.kext` 不在 EFI 内，需另行运行 `sudo bash Tools/install-gpu-stack.sh`（见根目录 README 第 4 节）。

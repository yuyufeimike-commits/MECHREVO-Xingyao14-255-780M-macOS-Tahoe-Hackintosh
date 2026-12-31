# 02 · EFI 与 OpenCore 说明

## 1. EFI 来源

`EFI/` 直接导出自本机实际运行的 ESP 分区 `/dev/disk0s5`（卷名 `ESP-MAC`，314.6 MB），并做了两项处理：

1. 删除非发布文件：`OC/config.plist.bak-*`（8 份历史配置备份，含真实三码）、`OC/Kexts-Backup-PreHardening/`、`.DS_Store`、`._*`。
2. **脱敏 SMBIOS**（`OC/config.plist → PlatformInfo → Generic`）：

| 字段 | 仓库占位符 | 说明 |
|---|---|---|
| `SystemProductName` | `MacBookPro16,1` | 保持 |
| `SystemSerialNumber` | `REPLACE_WITH_GENSMBIOS_SERIAL` | **必须换成自己的** |
| `MLB` | `REPLACE_WITH_GENSMBIOS_MLB` | **必须换成自己的** |
| `SystemUUID` | `00000000-0000-0000-0000-000000000000` | **必须换成自己的** |
| `ROM` | `11:22:33:44:55:66` | **必须换成 Wi-Fi 硬件 MAC**（`networksetup -getmacaddress Wi-Fi`） |
| `ProcessorType` | `3841`（Xeon W） | 保留（AMD 黑苹果常规伪装） |
| `SpoofVendor` | `true` | 保留 |

> 另外把 NVRAM `4D1FDA02-…:revcpuname` 从上游的 `AMD Ryzen™ 7 7840HS` 改为 `AMD Ryzen 7 H 255`（仅显示名，配合 `revpatch=sbvmm` / `revcpu=0`）。
> 真实三码请参考你自己的私有备份或重新生成；**不要把真实三码提交到公开仓库**。

## 2. 关键 config 设置

### NVRAM

| GUID / Key | 值 |
|---|---|
| `7C436110-AB2A-4BBB-A880-FE41995C9F82:boot-args` | `keepsyms=1 revpatch=sbvmm ipc_control_port_options=0 -amfipassbeta amfi=0x80 amfi_get_out_of_my_way=0x1 phxdebug=1 alcid=21 -nohe -ibtcompatbeta debug=0x100 -btleadv alcapplid=21 alcverbs=1` |
| `…:csr-active-config` | `7f080000`（0x087f） |
| `…:run-efi-updater` | `No` |
| `…:SystemAudioVolume` | `0x46` |
| `…:bluetoothExternalDongleFailed` | `00` |
| `…:bluetoothInternalControllerInfo` | 全零（14 字节） |
| `…:mtk-wifi-cc` | `CN` |
| `4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102:revpatch` | `sbvmm` |
| `…:revcpu` | `0` |
| `…:revcpuname` | `AMD Ryzen 7 H 255` |

### UEFI → Output（v1.2）

| 键 | 值 | 说明 |
|---|---|---|
| `UIScale` | **2**（v1.1 为 0） | boot.efi Apple logo 阶段按 2x 绘制；配合驱动 300×190 mm（见 Docs/16） |
| `Resolution` | `Max` | 不变 |
| `ForceResolution` | `False` | 不变 |

### DeviceProperties

- `PciRoot(0x0)/Pci(0x8,0x1)/Pci(0x0,0x6)`（HDEF/ALC256）：`layout-id = 21`；另加 `apple-layout-id = <15000000>`（21）。

### Kernel → Add（按加载顺序）

| # | Bundle | Enabled | 备注 |
|---|---|---|---|
| 1 | Lilu.kext | ✅ | |
| 2 | PhxSleepPolicy.kext | ✅ | 睡眠策略：强制 S4 休眠（见 Docs/15，尚未实测） |
| 3 | VirtualSMC.kext | ✅ | |
| 4 | AMFIPass.kext | ✅ | |
| 5 | PhxBringup.kext | ✅ | MinKernel 25.0.0；**B79 `8BA4FC6A…`**（v1.2 为 Build 68；见 Docs/17） |
| 6 | SMCBatteryManager.kext | ✅ | |
| 7 | ECEnabler.kext | ✅ | |
| 8 | AppleALC.kext | ✅ | 含 ALC256/layout21 ConfigData 耳机孔补丁（Docs/14） |
| 9 | SimpleHDA.kext | ✅ | MinKernel 25.0.0 / MaxKernel 25.99.99 |
| 10 | AppleMCEReporterDisabler.kext | ✅ | |
| 11 | RestrictEvents.kext | ✅ | |
| 12–13 | VoodooPS2Controller.kext (+Keyboard) | ✅ | |
| 14–16 | VoodooI2C 插件（Input / Services / GPIO） | ✅ | |
| 17 | VoodooI2C.kext | ✅ | |
| 18 | VoodooI2CHID.kext | ✅ | |
| 19 | IntelBluetoothFirmware.kext | ✅ | |
| 20 | IntelBTPatcher.kext | ❌ | 禁用，给 BTLEAdvFixup 让路 |
| 21 | BlueToolFixup.kext | ✅ | MinKernel 21.0.0 |
| 22 | USBPorts.kext | ❌ | 禁用 |
| 23 | PhxXhciKick.kext | ✅ | |
| 24 | PhxGpioProbe.kext | ✅ | |
| 25 | itlwm.kext | ❌ | 禁用（旧方案回退保留） |
| 26 | RealtekRTL8111.kext | ✅ | |
| 27 | PhxCPPC.kext | ✅ | |
| 28 | PhxS0ix.kext | ✅ | **v1.3 新增**：`v22.3.0 2CAA653D…`（White-Mac Scheduler 2.0，仅用 `PhxCLPC` + `pmChooseCPU`；S0i3 睡眠策略 gate 到 `ctl/sleep-mode`，见 Docs/17） |
| 29 | BTLEAdvFixup.kext | ✅ | MinKernel 25.0.0 / MaxKernel 25.99.99 |
| 30 | ForbiddenItlwm.kext | ✅ | MinKernel 25.0.0 / MaxKernel 25.99.99 |
| 31 | BrightnessKeys.kext | ✅ | F1/F2 亮度键 |

> `PhxS0ix.kext`：v1.1 曾因“本机不用 S0i3”移除；**v1.3 重新加入并启用**，只用于 `PhxCLPC` / `pmChooseCPU`（不启用 S0i3 睡眠，见 Docs/17）。

### ACPI → Add

| 文件 | Enabled | 用途 |
|---|---|---|
| SSDT-EC-USBX-LAPTOP.aml | ✅ | EC / USB 电源属性 |
| SSDT-PLUG-ALT.aml | ✅ | CPU 电源管理 |
| SSDT-PHXBKL.aml | ✅ | 背光相关（配合 PhxBacklight / BrightnessKeys） |
| SSDT-ALIB.aml | ✅ | **ALIBFIX rev 5**：ACAD._PSR（AC 识别）+ DPTC 功耗墙，见 Docs/13 |
| SSDT-S3-FAKE.aml | ✅ | 伪造 `_S3`（S4 休眠方案，见 Docs/15，尚未实测） |
| SSDT-ENTP.aml | ❌ | 禁用 |
| SSDT-BAT.aml | ❌ | 禁用 |
| SSDT-TPD0.aml | ❌ | 禁用 |

对应的 `.dsl` 源码一并保留在 `OC/ACPI/` 便于审阅。

`ACPI → Patch`：原有 4 条（SSDT-BAT / TPD0 的 rename）保持禁用；**新增启用 1 条**：`ALIB -> XLIB rename (firmware SSDT-1) so SSDT-ALIB ALIBFIX can load`（`Find 14 42 5D 'ALIB' 02` → `Replace 14 42 5D 'XLIB' 02`，Count 1，TableSignature SSDT）。

### Drivers / Tools / Resources

- Drivers：`apfs_aligned.efi`、`HfsPlus.efi`、`OpenRuntime.efi`、`OpenCanopy.efi`、`ResetNvramEntry.efi`（全部启用）。
- Tools：`OpenShell.efi`。
- Resources：Aurora/Moden26 主题（41 个 `.icns`）、Font、Audio、Label。
- `Misc → Boot`：`PickerMode=External`、`PickerVariant=Aurora\Moden26`、`PickerAttributes=145 (0x91)`、`Timeout=5`、`LauncherOption=Short`、`HideAuxiliary=false`。、`HibernateMode=Auto`（S4 休眠；见 Docs/15）
- `Booter → Quirks`：`DiscardHibernateMap=true`（S4 休眠；见 Docs/15）。
- `Misc → Security`：`SecureBootModel=Disabled`、`Vault=Optional`、`ScanPolicy=0`、`DmgLoading=Signed`、`AllowNvramReset=true`。

## 3. 生成自己的 SMBIOS（必须）

可用 GenSMBIOS / OpenCore Configurator 等工具，机型选 **MacBookPro16,1**：

1. 生成 `SystemSerialNumber`、`MLB`、`SystemUUID`（建议确认序列号在 Apple 检查页查不到，避免撞号）。
2. `ROM` 填 Wi-Fi 网卡硬件 MAC（6 字节，例如用 `networksetup -getmacaddress Wi-Fi` 读取；**不要**用 `ifconfig en0` 显示的私有 Wi-Fi 地址）。
3. 保持 `revpatch=sbvmm`、`revcpu=0`。
4. 修改后 `plutil -lint EFI/OC/config.plist` 检查语法。
5. 运行 `sudo bash Tools/install-efi.sh /dev/disk0s5` 写入 ESP（脚本会先检测占位符并备份原 EFI）。

## 4. EFI 之外的系统层组件（重要）

`PhxAccel.kext` **不在 EFI 中**，而是安装在 `/Library/Extensions/` 并通过 AuxKC 加载；`NVMTLDriver` 位于 `PhxGPU/Native/`；`/Users/Shared/gpu/` 下的脚本由 LaunchDaemon 在开机时拉起。因此只替换 EFI 不够，需按 README 第 4 节运行 `Tools/install-gpu-stack.sh`。

## 5. 已知 EFI 注意点

- 本 EFI 的 `itlwm.kext` 处于禁用状态但文件保留（15 MB）；如不使用回退方案可自行删除以减小体积（同时可删掉 config 中对应 Kernel Add 项）。
- `OC/Kexts/IntelBTPatcher.kext`、`USBPorts.kext` 均为保留但未启用；`PhxS0ix.kext` 本机不支持，已从仓库 EFI 移除。
- 首次启动后等待 90–120 秒再重启/睡眠，避免触发 `phxboot.sh` 的“上次未完成”熔断。
- 升级 macOS 前务必备份本 EFI 与 `PhxAccel.kext`；系统升级可能导致 25G83 的 ForbiddenItlwm 补丁与 Phx 驱动失效。

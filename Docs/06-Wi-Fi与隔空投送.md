# 06 · Wi-Fi 与隔空投送（AirDrop / AWDL / BLE）

## 1. 硬件与目标

- 网卡：**Intel AX211**（Wi-Fi `8086:2725`，Wi-Fi 6E，CNVi 形态）。
- 目标：原生 Wi-Fi（en0，非 HeliPort 用户态方案）+ 系统级 **隔空投送**（需要 `awdl0`、`llw0` 与 BLE 广播钩子）。
- 原方案 `itlwm 2.3.0 + HeliPort` 没有 AWDL，无法原生隔空投送，已替换。

## 2. 最终方案

- **`ForbiddenItlwm.kext 0.8.0-alpha.2`**（retropineaple/ForbiddenItlwm）：在 itlwm 基础上实现 IO80211 原生 Wi-Fi 接口与 AWDL（`awdl0`/`llw0`）。
- **`BTLEAdvFixup.kext 0.9.15`**（同项目）：修正 `bluetoothd` 的 BLE 广播路径，使隔空投送能通过 BLE 发现对端；需要 boot-arg `-btleadv`，且不能加载 `IntelBTPatcher`（冲突）。
- EFI 配置：
  - 禁用 `itlwm.kext`、`IntelBTPatcher.kext`（保留文件作回退）；
  - 启用 `BTLEAdvFixup.kext`、`ForbiddenItlwm.kext`（MinKernel 25.0.0 / MaxKernel 25.99.99）；
  - boot-args 追加 `-btleadv`。
- `IntelBluetoothFirmware` + `BlueToolFixup` 继续负责经典蓝牙（见 07 文档）。
- HeliPort 不再需要（可卸载）。

## 3. macOS 26.6.2（25G83）本地适配

上游 0.8.0-alpha.2 的官方支持列表未包含 25G83。本机用项目自带 `tools/check-my-mac.pl` 诊断：

- IO80211 全部 OK（`IO80211AWDLProtocol` 568 槽、1121/1121 imports、锚点 0/300/380/420/460/504/505/567 与守卫期望一致）；
- 只缺 `bluetoothd` 的两个模式（`randomAddress`、`extendedConnection`）。

本地修改（已包含在 `Patches/wifi-airdrop/patches-25G83/`）：

1. `BTLEAdvFixup/BTLEAdvPatches.hpp`：增加 **2583 组**（`randomAddress @0x510cce`、`extendedConnection @0x5108fc`，用 `llvm-objdump` 核实调用位移）。
2. `include/AWDLBuildGuard.hpp`：加入 25G83 条目。
3. 重新生成 `tools/check-my-mac.pl`（输出见 `Patches/wifi-airdrop/check-my-mac-25G83-v2.txt`，`RESULT: everything ForbiddenItlwm and BTLEAdvFixup rely on matches this build.`）。

构建产物：`ForbiddenItlwm.kext`（17 MB，marker `forbidden-0.8.0-alpha.2`）与 `BTLEAdvFixup.kext` 0.9.15，已打包在 `EFI/OC/Kexts/`。

> 注：`check-my-mac-25G83-v2.txt` 中 Instant Hotspot 的 `irkAdd/irkRemove/irkClear` 显示 `NO PATTERN`（仅实验性 Instant Hotspot 需要，不影响隔空投送）。

## 4. 验证（本机实测）

```text
kmutil showloaded:
  com.retropineaple.ForbiddenItlwm (0.8.0)
  com.retropineaple.BTLEAdvFixup (0.9.15)
  as.acidanthera.BlueToolFixup (2.7.2)
  com.zxystd.IntelBluetoothFirmware (2.5.3)
  （itlwm、IntelBTPatcher 未加载）
ioreg:
  ItlwmAWDLBuildCheck = verified
  ItlwmAWDLInterfaceBuild = forbidden-0.8.0-alpha.2
  ITLAWDLSchedStatus = on (default); fallbacks 0, resumed after a pause 0, firmware faults 0
  ITLAWDLCoexAdded = Yes, ITLAWDLCoexChannel = 149
  BTLEAdvVerifyLookupMatch = 1
  BTLEAdvEventPipes = 1
  BTLEAdvExtraCommands = 5
ifconfig:
  awdl0: flags=8843<UP,BROADCAST,RUNNING,...>
  llw0:  flags=8863<UP,BROADCAST,SMART,RUNNING,...>
```

- 实测过程中 en0 曾正常获取 DHCP 地址并联网（系统设置/菜单栏 Wi-Fi 可连接）。
- 一键验证：`Tools/verify-system.command` 的【4】节；或运行 `Patches/wifi-airdrop/verify-after-reboot.sh`（会打印 kext、AWDL/BTLEAdv 状态与接口信息）。

### 已知限制

1. **控制中心 Wi-Fi 面板不显示当前 SSID**（`networksetup -getairportnetwork en0` 可能显示未关联），但系统设置 → Wi-Fi 与菜单栏可正常连接/切换。这是 ForbiddenItlwm 在 Tahoe 上的已知回传不完整问题。
2. **端到端隔空投送未在 iPhone/Mac 上完成实传验收**：本机当时只有安卓手机（一加 Ace 5 竞速版，天玑 9400e，不支持 AWDL），因此只验证到驱动层（`awdl0`/`llw0` UP、BuildCheck verified、BTLEAdv 钩子路由、AWDL 调度 on）。如你有 iPhone/iPad/Mac，请实测：双方打开 AirDrop（接收方设为“所有人”或联系人），Mac 端在访达侧边栏选“隔空投送”发送文件。若失败请抓取 `log show --last 2m --predicate 'eventMessage CONTAINS "ForbiddenItlwm" OR eventMessage CONTAINS "BTLEAdv" OR subsystem CONTAINS "sharing"'` 反馈。
3. 路由器若与 AWDL 80MHz 信道冲突（149–161/44 等），可能影响速率；可通过 `itlawdlsched` 等上游参数微调（见上游 README）。

## 5. 重建 / 升级上游驱动

1. 下载 `retropineaple/ForbiddenItlwm` 0.8.0-alpha.2 源码与 MacKernelSDK。
2. 用 `Patches/wifi-airdrop/patches-25G83/` 中三个文件覆盖对应文件（`BTLEAdvPatches.hpp`、`AWDLBuildGuard.hpp`、`check-my-mac.pl`）。
3. 按项目脚本构建 `ForbiddenItlwm.kext` 与 `BTLEAdvFixup.kext`（本次构建日志见 `Patches/wifi-airdrop/build-forbidden.log`）。
4. 替换 EFI 中两个 kext，`plutil -lint config.plist`，重启。

## 6. 回滚到 itlwm + HeliPort

- 用备份的旧 `config.plist`（ESP 上 `config.plist.bak-itlwm-*` 或本机私有备份）恢复：启用 `itlwm.kext`，禁用 `ForbiddenItlwm`/`BTLEAdvFixup`，去掉 `-btleadv`；重启后安装/启动 HeliPort 连接 Wi-Fi。
- 注意：回滚后**没有隔空投送/AWDL**。

## 7. 相关文件

- EFI：`ForbiddenItlwm.kext`、`BTLEAdvFixup.kext`、`itlwm.kext`（Disabled）、`config.plist`
- 补丁：`Patches/wifi-airdrop/patches-25G83/`、`check-my-mac-25G83-v2.txt`、`build-forbidden.log`、`verify-after-reboot.sh`
- 许可证：`Patches/wifi-airdrop/LICENSE-ForbiddenItlwm-GPL2.txt`

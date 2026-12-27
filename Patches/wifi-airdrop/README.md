# Wi-Fi 与隔空投送（ForbiddenItlwm / BTLEAdvFixup · 25G83 本地适配）

详见 [Docs/06-Wi-Fi与隔空投送.md](../../Docs/06-Wi-Fi与隔空投送.md)。

## 文件

| 文件 | 说明 |
|---|---|
| `patches-25G83/BTLEAdvPatches.hpp` | 在 `retropineaple/ForbiddenItlwm` 0.8.0-alpha.2 基础上增加 2583 组（`randomAddress @0x510cce`、`extendedConnection @0x5108fc`） |
| `patches-25G83/AWDLBuildGuard.hpp` | 增加 macOS 26.6.2（25G83）条目 |
| `patches-25G83/check-my-mac.pl` | 重新生成的诊断脚本（25G83 支持） |
| `check-my-mac-25G83-v2.txt` | 本机诊断输出：`RESULT: everything ForbiddenItlwm and BTLEAdvFixup rely on matches this build.` |
| `build-forbidden.log` | 本地构建日志（ForbiddenItlwm.kext / BTLEAdvFixup.kext） |
| `verify-after-reboot.sh` | 重启后验证：kext 加载、AWDL/BTLEAdv 状态、awdl0、Wi-Fi |
| `LICENSE-ForbiddenItlwm-GPL2.txt` | 上游 GPL-2.0 许可证 |

## 重建方法

1. 下载上游 `retropineaple/ForbiddenItlwm` v0.8.0-alpha.2 源码。
2. 用 `patches-25G83/` 中对应文件覆盖仓库中的同名文件。
3. 按上游文档构建 `ForbiddenItlwm.kext` 与 `BTLEAdvFixup.kext`（需要 MacKernelSDK / Lilu）。
4. 替换 EFI 中两个 kext，保持 `IntelBTPatcher`/`itlwm` 禁用，boot-args 含 `-btleadv`，重启。

## 已知限制

- 控制中心 Wi-Fi 面板可能不显示当前 SSID（系统设置/菜单栏正常）。
- 端到端隔空投送需 iPhone/Mac 对端实测（本机当时只有安卓手机，仅验证到 AWDL/BLE 驱动层就绪）。

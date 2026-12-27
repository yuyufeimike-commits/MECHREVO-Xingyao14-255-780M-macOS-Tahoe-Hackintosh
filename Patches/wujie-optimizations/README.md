# 无界补丁优化脚本（最新 Wujie 方案）

详见 [Docs/03-显卡与无界补丁优化.md](../../Docs/03-显卡与无界补丁优化.md)。

本目录整理自上游 `lhdswl/mechrevo-wujie14-macos-tahoe` 的一键优化脚本，并已按本机 **星耀14 255** 适配（ESP 分区 `/dev/disk0s5`、卷名 `ESP-MAC`、`/Users/Shared/gpu` 等）。

## 目录

### `scripts-780M/`（本机实际使用的一键 `.command` / `.sh`）

| 脚本 | 作用 |
|---|---|
| `10-tier1-revpatch.command` | `revpatch=sbvmm`、`revcpu=0`（防 SIGBUS） |
| `20-tier2-userspace.command` | Tier2 用户态性能包（NVMTLDriver 补丁 / RADV flat-namespace / dlopen 加速） |
| `30-verify.command` / `.sh` | 全栈验收 |
| `40-kernel-stack.command` + `40b-config-add-cppc.sh` | PhxBringup / PhxAccel / PhxCPPC 内核栈 |
| `45-cppc-daemon.command` | `phxcppcd.sh` + LaunchDaemon |
| `50-vcn-av1.command` | VCN 4.0.2 + AV1（固件/驱动/插件/`phx_av1`） |
| `60-wujiebar.command` | WujieBar.app + LaunchAgent |
| `70-native-metal.command` / `71-native-metal-ws.command` | PhxNativeMetal（Apps / WindowServer） |
| `90`–`95` | 各阶段回滚 |

> 这些脚本内含本机路径与备份文件名（如 `/Users/Shared/gpu/backup-pre-*`），在新机器上运行前请先阅读并修改；运行前务必先备份 EFI 与 `/Library/Extensions`。
> 历史失败的 120Hz 实验脚本、日志、个人清理脚本未打包（避免误导与隐私）。

### `scripts-macos/`（上游适配脚本）

`fix_restrictevents_cpuname.sh`、`install_kernel_hardening_b68_v21_4.sh`、`install_nvmtl_barrier_fix.sh`、`install_upstream_perf_pack.sh`、`install_phxs0ix_v21_5.sh`、`install_ext_display.sh`、`install_vcn.sh`、`install_av1_hw_vt.sh`、`install_av1_phxaccel.sh`、`install_wujiebar.sh`、`install_security_hardening_hot.sh`、`switch_metal_driver.sh`、`toggle_instant_hotspot.sh`、`strip_radv_flat_binds.py`、`phxcppcd.sh`、`fix_bluetooth.sh`、`recover_vcn.sh` 及对应 rollback。

其中 `switch_metal_driver.sh` 的 `BUILD_BUNDLE` 已改为指向本仓库 `Components/NVMTLDriver.bundle`，可直接：

```bash
sudo bash scripts/macos/switch_metal_driver.sh --status
sudo bash scripts/macos/switch_metal_driver.sh --upgrade-ws   # 安装 M9E 并启用 WindowServer 原生 Metal
sudo bash scripts/macos/switch_metal_driver.sh --radv         # 回退 RADV
```

## 本机已安装状态

- PhxBringup B68、PhxAccel（本仓库最终版）、PhxCPPC 1.0.3、PhxGpioProbe、PhxXhciKick 已加载。
- NVMTLDriver M9E（sha256 `35dae228…031a`）已启用；`PHX_NATIVE_ALLOW_NN=1` 由 LaunchAgent 设置。
- VCN 4.0.2 / AV1 已安装（上游验证通过）。
- 未启用：外接显示（缺 `vbios.bin`）、S0i3（硬件不支持）。

# 星耀14Bar（定制版 WujieBar）

本目录是面向 **机械革命 星耀14 255（R7 H 255 / Radeon 780M）** 定制的菜单栏工具。基于上游 `lhdswl/mechrevo-wujie14-macos-tahoe` 的 `WujieBar`（MIT / GPL-2.0）修改，显示名改为 **星耀14Bar**，版本 `1.1.0`。

> 为了兼容已有安装路径与 LaunchAgent，bundle 路径仍为 `/Applications/WujieBar.app`，可执行文件名仍为 `WujieBar`，Bundle ID 仍为 `com.wujie14.wujiebar`。

## 相对原版 WujieBar 的改动

| 项目 | 原版行为 | 本机问题 | 定制版处理 |
|---|---|---|---|
| S0i3 睡眠体检 / 睡眠子菜单 | 显示 S0i3/PhxS0ix 状态并允许切睡眠模式 | 本机 DSDT 无 `EC0.ECS3`、无 S3，`PhxS0ix.kext` 未加载，菜单项无效且误导 | 删除睡眠子菜单、`sleepStatusItem`/`sleepItems`、`selectSleepMode` |
| 刷新率切换（120Hz/60Hz） | 菜单可切 120/60Hz，三档预设也会切刷新率 | `PhxAccel` 在 `start()` 内把 OTG0 `V_TOTAL` 固定为 1920（硬件 120Hz）；运行时切 60Hz 只改软件 VBL，造成软硬错位/冻结风险 | 删除 `setRefreshRate`、`hz120Item`/`hz60Item`、`set120Hz`/`set60Hz`；三档预设不再改刷新率 |
| 刷新率同步体检 | 无 | 无法发现系统设置被切到 60Hz | 新增动态刷新率体检项：低于 100Hz 时警告“请在系统设置选回 120Hz” |
| `pmwatch` 菜单 | 打开功耗监控窗口 | 依赖本机不存在的 PhxS0ix/RSMU 数据 | 删除 `pmwatch` 菜单与 `openPmWatch` |
| 健康检查项 | 含 S0i3 等无效项 | — | 精简为 6 项：Metal、VCN、零拷贝、GPU 内核稳定、刷新率、Wi-Fi；摘要动态 `N/N` |
| VCN 体检 | 只判断 VCN 是否加载/卡死 | 硬解+硬编并发会卡死；MMHUB `fault status` 与 `bad` 都需监控 | 卡死显示“需重启恢复硬解”；MMHUB 改为 `fault status != 0 \|\| bad != 0` 报错并同时展示；识别 `phxva-no-enc` 显示“仅硬解（硬编已禁用，防并发卡死）” |
| 品牌 | WujieBar / 无界14 | — | 文案、登录/退出提示、图标（四角星+闪电）、菜单项“仅显示星耀图标”改为星耀14 |

## 健康检查（6 项）

1. **Metal 驱动**：PhxNativeMetal 是否全原生、进程是否一致；
2. **视频硬解 (VCN)**：内核加载、插件包、暂停/卡死/MMHUB 故障、仅硬解模式；
3. **零拷贝送显 (DCN)**：VMID15 直扫、故障计数、关闭状态；
4. **GPU 内核稳定**：hang kills、GC fault、VM 显存不足；
5. **刷新率**：当前显示 Hz，低于 100 警告切回 120Hz；
6. **Wi-Fi**：en0 / awdl0 状态。

## 控制桥

星耀14Bar 通过 `/Users/Shared/gpu/ctl/` 免密切换（由 root 守护 `local.phxcppcd` 每 2 秒读取）：

| 文件 | 取值 | 说明 |
|---|---|---|
| `cppc-mode` | `auto` / `epp <0-255>` | CPU EPP（电池 auto→208；AC auto→128） |
| `cppc-boost` | `1` / `0` | CPU Boost 开/关 |
| `gfxoff` | `1` / `0` | GFXOFF/CG 开/关 |
| `gpu-cap` | `auto` / `eco` / `silent` / `max` | GPU 频率策略（见 Docs/11） |
| `zerocopy` | `1` / `0` | DCN 零拷贝送显开/关 |
| `vcn` | `decode`（默认推荐）/ `full` / `off` | 仅硬解 / 硬解+硬编 / 暂停 VCN |

## 构建

```bash
cd Components/xingyao14bar
bash build.sh
```

需要 Xcode Command Line Tools（`swiftc`）。产物为 `WujieBar.app`。

## 安装 / 更新

推荐随整合包一起安装：

```bash
sudo bash Tools/install-gpu-stack.sh
```

脚本会备份旧 `/Applications/WujieBar.app`，安装本目录的 `WujieBar.app`、安装 `~/Library/LaunchAgents/com.wujie14.wujiebar.plist`，并在 GUI 会话中启动。

手动安装：

```bash
pkill -x WujieBar || true
sudo rm -rf /Applications/WujieBar.app
sudo ditto --norsrc --noextattr Components/xingyao14bar/WujieBar.app /Applications/WujieBar.app
sudo cp Components/LaunchAgents/com.wujie14.wujiebar.plist ~/Library/LaunchAgents/
sudo chown "$USER":staff ~/Library/LaunchAgents/com.wujie14.wujiebar.plist
open -a /Applications/WujieBar.app
```

## 回滚到原版 WujieBar

- 若保留原版备份：恢复 `/Applications/.WujieBar.app.orig`（或旧 `.WujieBar.app.orig`）到 `/Applications/WujieBar.app` 后重启应用。
- 或重新运行上游安装脚本：`sudo bash Patches/wujie-optimizations/scripts-macos/install_wujiebar.sh`（注意上游原版仍包含本机无效的 S0i3/60Hz 切换，不建议长期使用）。

## 注意

- **不要**用系统设置或旧版工具把内屏切到 60Hz：本机硬件固定 120Hz；确需 60Hz 请用 boot-arg `-phxvtotal120off` 重启（见 `Docs/04-120Hz原生刷新率.md`）。
- VCN 默认 `decode`（仅硬解）；`full` 模式下同时硬解+硬编会卡死 VCN（需重启恢复），详见 `Docs/12-星耀14Bar定制与VCN并发修复.md`。
- GFXOFF 开关与 SMU 握手有效，但 120Hz 桌面持续合成时 GPU 忙，通常不会进入空闲 GFXOFF；详见 `Docs/11-调频与零拷贝实测报告.md`。

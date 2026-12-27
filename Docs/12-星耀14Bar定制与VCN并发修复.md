# 12 · 星耀14Bar 定制与 VCN 并发卡死修复

> 本章说明对无界 14 项目自带 `WujieBar.app` 的审计结果、面向星耀14 255 的定制修改，以及 VCN 硬解+硬编并发卡死的根因与默认规避方案。相关文件：
> - `Components/xingyao14bar/`（定制源码 `WujieBar.swift`、`WujieBar.app`、`build.sh`、说明）
> - `Patches/vcn-decode-only/`（`vt_test.swift`、`vt_test`、`verify-vcn.sh`、说明）
> - `Components/gpu-boot/phxcppcd.sh`（默认 `vcn=decode`、VCN 卡死修复状态）

## 1. 原版 WujieBar 审计（哪些对本机有效/无效）

| 功能 | 对本机是否有效 | 依据 | 处理 |
|---|---|---|---|
| 控制桥 `/Users/Shared/gpu/ctl/` 调 CPPC/GPU/GFXOFF/零拷贝/VCN | ✅ 有效 | 实测 sysctl 回读与压测均生效（见 Docs/11） | 保留 |
| 健康检查（Metal/零拷贝/GPU 稳定/Wi-Fi） | ✅ 有效 | 与 `verify-system.command` 一致 | 保留并精简为 6 项 |
| S0i3 / PhxS0ix 体检与睡眠子菜单 | ❌ 无效 | 本机 DSDT 无 `EC0.ECS3`、无 S3；`PhxS0ix.kext` 未加载（仓库 EFI 已移除） | 删除睡眠菜单与相关代码 |
| 运行时 120Hz/60Hz 切换 | ❌ 有害 | `PhxAccel::start()` 已把 OTG0 `V_TOTAL` 固定为 1920（硬件 120Hz）；运行时切 60Hz 只改软件 VBL，软硬错位/冻结风险 | 删除 `setRefreshRate` 及 60/120 菜单项；三档预设不再改刷新率 |
| `pmwatch` 功耗监控窗口 | ❌ 无效 | 依赖本机不存在的 PhxS0ix/RSMU 数据 | 删除菜单与 `openPmWatch` |
| 刷新率同步提示 | ❌ 原版缺失 | 需要及时发现系统设置被切到 60Hz | 新增动态体检项（<100Hz 警告切回 120Hz） |
| VCN 体检 | ⚠️ 不完整 | 原版未覆盖“硬解+硬编并发卡死”、MMHUB `fault status` 锁存、decode-only 状态 | 增强 VCN 体检（见下） |

## 2. 定制版星耀14Bar（1.1.0）修改点

- **品牌**：显示名/菜单文案改为“星耀14Bar”；登录/退出文案、图标改为四角星+闪电；菜单项“仅显示星耀图标”。bundle 路径仍 `/Applications/WujieBar.app`、可执行文件 `WujieBar`、Bundle ID `com.wujie14.wujiebar`（保持 LaunchAgent 兼容）。
- **删除无效/危险项**：
  - 删除 `sleepStatusItem`、`sleepItems`、`selectSleepMode`、S0i3 体检项；
  - 删除 `setRefreshRate`、`hz120Item`/`hz60Item`、`set120Hz`/`set60Hz`，三档预设不再调用切刷新率；
  - 删除 `pmwatch` 菜单与 `openPmWatch`。
- **健康检查 6 项**：Metal、VCN、零拷贝、GPU 内核稳定、刷新率、Wi-Fi；摘要动态 `N/N`。
- **VCN 体检增强**：
  - `stuck>0` → 红色“内核卡死=N（需重启恢复硬解）”；
  - `phxva-off` → 黄色“已手动暂停（当前为软解）”；
  - MMHUB 判定改为 `bad != 0 || fault status != 0`（干净启动两者均为 0；VCN 卡死时 `fault status=0x00e43b5d`），文案同时显示 `fault=0x... bad=0x...`；
  - `phxva-no-enc` → 绿色“H.264 / HEVC / VP9 / AV1 硬解就绪（硬编已禁用，防并发卡死）”；
  - 内核统计行同时显示 MMHUB `fault` 与 `bad`。
- **刷新率体检**：动态读取当前显示 Hz；低于 100Hz 时警告“请在系统设置选回 120Hz”。

## 3. VCN 并发卡死与默认 decode-only

### 3.1 根因

- 本机 VCN 4.0.2 Unified Ring 在**同一时间段硬解 + 硬编并发**时卡死（Photos 导出 H.264 的 `VideoConversionService` 与 `AVAssetReader`+`AVAssetWriter` 并发转码均可复现）。
- 卡死特征：`debug.phxvcn_stat` 出现 `stuck=1`、`UVD_POWER_STATUS 0x104`、`UVD_STATUS 0x46`、`RPTR/WPTR` 不一致、`longest pending 10000 ms`；日志 `H264 VCN encode err rc=-536870184`；输出 0 字节；MMHUB `fault status=0x00e43b5d`。
- 单独硬解、单独硬编均正常；卡死后 `debug.phxvcn` 仍为 1，`repair-vcn` 无法热复位，只能重启。

### 3.2 修复/规避

1. **默认 `ctl/vcn=decode`**：`phxcppcd` 创建 `/Library/GPUBundles/phxva-no-enc`，保留 PhxVADriver 硬解，禁用硬编；VideoToolbox 硬编请求自动回退软件编码（`AVAssetWriter` / `VTEncoderXPCService` 正常完成）。实测并发转码 60 帧成功、输出 921,730 字节、`stuck=0`；4K AV1 10bit 硬解仍走 VCN（2.833s / 300 帧）。
2. **仓库版 `phxcppcd.sh`**：
   - `ctl/vcn` 缺失/为空时默认写入 `decode`（用户显式 `full`/`off` 仍生效）；
   - `repair-vcn` / `repair-all` 先检查 `debug.phxvcn_stat` 的 `stuck`，若 `stuck>0` 则写入 `repair-status`：`warn ... VCN 已卡死（stuck=N），需重启恢复（无法热复位）`，不再误报 `ok`；
   - `daemon-state` 的 `sleep=` 缺省值由 `s0i3` 改为 `off`（本机无 PhxS0ix，避免状态误导）。
3. **验证工具**：`Patches/vcn-decode-only/verify-vcn.sh` 自动识别当前模式；`full` 模式只测解码并跳过并发转码，避免把机器测卡死；`decode` 模式跑编码回退 + 并发转码并检查 `stuck=0`。
4. **WujieBar 体检**：识别 `decode` 模式并提示；卡死时红色告警“需重启恢复硬解”。

> 说明：已安装系统上的 `/Users/Shared/gpu/phxcppcd.sh` 为 root 所有，仓库版修改需管理员权限重新安装后才会生效；当前系统通过已有的 `ctl/vcn=decode` 文件已经处于安全的 decode 模式。

## 4. 安装与回滚

### 安装

```bash
# 一键安装（会备份旧 WujieBar.app 到 /Users/Shared/gpu/backup-pre-repo-install-*/WujieBar.app.old）
sudo bash Tools/install-gpu-stack.sh
```

或手动安装 `Components/xingyao14bar/WujieBar.app` 与 `Components/LaunchAgents/com.wujie14.wujiebar.plist`（见 `Components/xingyao14bar/README.md`）。

### 回滚

| 场景 | 操作 |
|---|---|
| 回到仅硬解（推荐） | `echo decode > /Users/Shared/gpu/ctl/vcn`（约 2 秒生效，生成 `phxva-no-enc`） |
| 恢复硬编（注意并发风险） | `echo full > /Users/Shared/gpu/ctl/vcn`（删除 `phxva-no-enc`/`phxva-off`）；避免同时硬解+硬编 |
| 暂停 VCN（纯软解） | `echo off > /Users/Shared/gpu/ctl/vcn`（生成 `phxva-off`） |
| VCN 已卡死 | 重启系统（唯一恢复方式）；重启后确认 `stuck=0`、`fault status=0x0` |
| 回退原版 WujieBar | 恢复 `/Applications/.WujieBar.app.orig`（或 `WujieBar.app.old`）到 `/Applications/WujieBar.app`，或运行 `sudo bash Patches/wujie-optimizations/scripts-macos/install_wujiebar.sh`；不推荐（会带回无效 S0i3/60Hz 菜单） |
| 关闭 GFXOFF/零拷贝 | `echo 0 > /Users/Shared/gpu/ctl/gfxoff` / `echo 0 > /Users/Shared/gpu/ctl/zerocopy` |

## 5. 已知限制

- decode-only 模式下硬编走 CPU 软件编码，导出/转码速度变慢、CPU 占用升高；这是为稳定性做的取舍。
- `full` 模式下 VCN 硬解+硬编并发仍会卡死；在驱动/固件层面根治前，不建议日常使用 `full` 做转码或 Photos 导出。
- GFXOFF 实际空闲进入需要 GPU 空闲（息屏/无桌面合成）；本机睡眠/息屏未修复，暂未实测省电效果（见 Docs/11 第 6 节）。
- S0i3 睡眠修复仍在调研阶段，尚未实施；星耀14Bar 已移除相关无效菜单。

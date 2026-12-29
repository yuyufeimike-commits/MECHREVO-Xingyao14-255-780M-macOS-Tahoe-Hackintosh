# 内屏 300×190 mm HiDPI / 登录分辨率修复（v1.2 新增，2026-12-29 实测生效）

> 对应上游 `lhdswl/mechrevo-wujie14-macos-tahoe` 的 **Issue #4**（内屏 head0 不提供 EDID → 72 dpi / 47" 误报）与 `d20ee21`「PhxAccel 300×190 mm HiDPI & race-free cold boot」。  
> 本目录 = 在 v1.1 `Patches/120hz/phxfb_wujie14.cpp`（120Hz + DPCD 亮度 + probe v2 + reprobe）基础上叠加的 **300×190 mm / NativeFlag / 快速刷新率测量** 补丁与安装包。

## 1. 现象与根因

- 开机（含自动登录被 cookie 锁定 / 睡眠自动关机后的首次登录）时，**登录界面按 2880×1800 @1x 排版**（字体 252pt、Apple logo 偏小）；输入密码后系统切到你保存的 UI 档位 `1440×900 @2x HiDPI`，触发一次 **2880×1800 → 1440×900 显示重配**。
- 2026-12-29 11:38 那次启动实测：窗口服务器做了两次重配 `11:38:09.282→14.019`（4.74 s）与 `11:38:29.701→39.477`（**9.78 s**），期间 `WindowServer` 59 次 `synchronize timed out` / `timed out fence` / `Render::Server callback delayed`（最长 2.79 s），锁屏 UI 图层一直没画出来，屏幕停在白/灰底护盾窗口 → 用户说的**白屏**；Safari/终端还会因坐标换算错位飞到 `Y=-870`。手动切分辨率（08:01/08:08/08:10）只有 0.6–0.7 s。
- 根因（与上游 Issue #4 一致）：
  1. `PhxAMDFB::getInformationForDisplayMode()` 上报模式时 **没有填 `imageWidth` / `imageHeight`**，native 模式也没有 `kDisplayModeNativeFlag`；
  2. 系统里没有 `DisplayProductID-717` 覆盖 → 内屏被识别为未知显示器 `unkn/0x717`，按默认 **72 dpi** 计算 `2880/72=40"`、`1800/72=25"` → 对角约 **47.2"** 的“超大屏”；
  3. `/Library/Preferences/com.apple.windowserver.plist` 与用户 `ByHost` 里还残留 1x `2880×1800` 单屏条目；
  4. EFI `config.plist` 的 `UEFI.Output.UIScale=0`，boot.efi 的 Apple logo 阶段也是 1x。
- 2026-12-27 曾试过“detailed timing 补丁”，它会破坏 HiDPI（Docs/04 §2.3 已记录并移除）；本次按上游方案只补物理尺寸 + NativeFlag，不碰 detailed timing。

## 2. 改动内容

### 2.1 `phxfb_wujie14.cpp`（本目录 `phxfb_wujie14.cpp`，v1.2 最终版）

相对 `Patches/120hz/phxfb_wujie14.cpp` 只改 4 处（完整 diff 见 `phxfb_hidpi_300x190_mm.patch`，88 行）：

1. 成员：`bool fPanelDimsValid`、`kPanelWidthMM=300`、`kPanelHeightMM=190`。
2. `getInformationForDisplayMode()`：`fPanelDimsValid` 时填 `info->imageWidth=300`、`info->imageHeight=190`，且 native 模式（`x < 0`）加 `kDisplayModeNativeFlag`。
3. `start()`：`fPanelDimsValid = (fWidth==2880 && fHeight==1800 && ((fHTotal==3040 && fVTotal==1889) || (fHTotal==3080 && fVTotal==1920))) && !-phxnodims`；发布 `PhxFBPanelDimsMM = (300<<16)|190`；日志改为 `modes: HiDPI=.. scaled=.. dualRefresh=.. dims=300x190mm (8 modes)`。同时兼容本机开机 120Hz 后的 `3080×1920` 与上游 `3040×1889` 时序。
4. `measureRefresh()`：把固定的 `IOSleep(2000)` 改为 **边沿同步快速测量**（100 µs 轮询 OTG0 帧计数跳变 → 锁存 `c0/t0` → `IOSleep(100)` → 再等一次跳变锁存 `c1/t1`；测点误差 ≤100 µs，<0.09% @120Hz；边沿丢失/帧数 <4 自动回退 2000 ms 旧逻辑）。开机 OTG 模式等待从 2 s 降到 ~0.1 s。

启动参数：`-phxnodims` 可关闭尺寸上报；`-phxhidpioff` / `-phxscaleoff` / `-phxrefreshoff` / `-phxvtotal120off` 照旧。

### 2.2 `DisplayProductID-717`（本目录）

安装到 `/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-756e6b6e/DisplayProductID-717`（`DisplayVendorID=1970170734` 即 `0x756e6b6e`，`DisplayProductID=1815` 即 `0x717`）：

- `DisplayProductName = Built-in Retina Display`、`IODisplayIsDigital = true`
- `DisplayHorizontalImageSize=300`、`DisplayVerticalImageSize=190`、`target-default-ppmm=9.6`、`IOGFlags=4`
- `DisplayPixelDimensions = 2880×1800`（`AAALQAAABwg=`）
- `scale-resolutions`：上游 17 档（含 1440×900@2x 等）

### 2.3 `install_hidpi_fix.sh`（本目录，root）

1. 用仓库 `Components/PhxAccel.kext`（v1.2 新构建）替换 `/Library/Extensions/PhxAccel.kext`；
2. 安装 `DisplayProductID-717` 并 `defaults write /Library/Preferences/com.apple.windowserver DisplayResolutionEnabled -bool true`；
3. 清理 WindowServer plist 中残留的 1x `2880×1800` 单屏条目（保留 `1440×900 @2x 120Hz` 与多屏条目）；
4. 挂载 ESP（默认 `/dev/disk0s5`，可用 `ESP_DEV=` 覆盖）把 `UEFI.Output.UIScale` 设为 **2**；
5. 调 `/Users/Shared/gpu/kinst.sh` 重建 AuxKC。

备份：`/Users/Shared/gpu/backup-pre-hidpi-<时间戳>`（软链 `backup-pre-hidpi-latest`），含旧 `PhxAccel.kext`、旧 AuxKC、两份 windowserver plist、旧 `config.plist`、旧 `DisplayProductID-717`（若有）。

```bash
# 在仓库根目录
osascript -e 'do shell script "bash <仓库>/Patches/hidpi/install_hidpi_fix.sh > /Users/Shared/hidpi-fix.log 2>&1" with administrator privileges'
# 或
sudo bash Patches/hidpi/install_hidpi_fix.sh
```

> 注意：`osascript` 的 `with administrator privileges` 必须写在 `osascript -e '...'` **单引号内部**，写到外面会以普通用户身份执行。

### 2.4 `rollback_hidpi_fix.sh`（本目录，root）

从 `backup-pre-hidpi-latest` 恢复旧 `PhxAccel.kext`、旧 AuxKC、WindowServer plist、`DisplayProductID-717`、EFI `UIScale`（取备份 `config.plist` 原值），然后重启。

### 2.5 重建 PhxAccel

`Patches/phxaccel-build/build_phxaccel.sh` 的 `PHXFB` 已改为引用本目录 `phxfb_wujie14.cpp`（`../hidpi/phxfb_wujie14.cpp`）。构建配方同 `Patches/phxaccel-build/README.md`。产物 UUID：

- v1.1：`540D196C-6B40-3936-A3EF-867962F58036`（410,480 B）
- v1.2：`B36D8116-1769-3B37-ADD3-9926A05F83D7`（410,528 B，ad-hoc 签名，`Components/PhxAccel.kext` 已更新）

## 3. 实测验证（2026-12-29 12:38 重启后）

启动日志（`evidence/20261229-hidpi-boot-1238.txt` 有摘录）：

```text
12:38:23.779 PhxFB: console: 2880x1800 row 11520 depth 32 ...
12:38:24.098 PhxFB: vtotal120: OTG0 V_TOTAL 3840 -> 1920 ...
12:38:24.206 PhxFB: refresh: OTG0 3080x1920 totals, 13 frames in 108529 us -> 120.000 Hz
12:38:24.206 PhxFB: modes: HiDPI=1 scaled=1 dualRefresh=1 dims=300x190mm (8 modes)
12:38:31.730 PhxFB: VBL handler 1: PhxAMDFB
12:38:31.931 WindowServer: CGXDisplaysWillReconfigure
12:38:34.006 WindowServer: CGXDisplaysDidReconfigure / Reconfiguration finished
12:38:34.007 WindowServer: Metal compositor activated.
```

| 指标 | v1.1（11:38 启动） | v1.2（12:38 启动） |
|---|---|---|
| `PhxFB: modes` | 无 dims | **`dims=300x190mm`** |
| 开机 `measureRefresh` 耗时 | 2000 ms（固定 IOSleep） | **108.5 ms**（13 帧，120.000 Hz） |
| 登录阶段显示重配 | 4.74 s + **9.78 s**（2880×1800 1x → 1440×900 2x） | **2.075 s**（`12:38:31.931→34.006`，一次正常 mode set `0x0→0x1`） |
| 锁屏/登录界面 frame | 2880×1800 @1x（字体 252pt） | **1440×900**（`IASPShieldWindow {{0,0},{1440,900}}`，`12:38:33.077`） |
| 当前 `CGDisplayMode` / `CGDisplayScreenSize` | 1440×900 px 2880×1800，识别成 47" | `1440x900 px=2880x1800`，**`299.8x189.7 mm`**，120.0 Hz |
| WindowServer 登录过渡超时 | 59 次（最长延迟 2.79 s） | 仍存在（见 §4，白屏未解决） |

核验命令：`bash Patches/hidpi/verify-hidpi.sh`。

> 说明：12:38 启动仍有 2.075 s 的重配和 `IASPShieldWindow`/Installer Progress 阶段，原因是 WindowServer 每次启动都要从默认模式初始化一次（与 HiDPI 档位切换无关）；过去那种 2880→1440 的 9.78 s 重配与 1x 超大 UI 不再出现，Apple logo（`UIScale=2`）和锁屏窗口从启动起就是 2x。

## 4. 未解决 / 已知问题（务必如实看待）

- **开机首次锁屏仍白屏（12-29 12:38 实测依旧存在）**：虽然分辨率重配从 9.78 s 降到 2.08 s，但 WindowServer 在开机登录过渡仍出现 CoreAnimation 渲染停顿：
  - `12:38:38.656–38.979 synchronize timed out for ad84b68b with (96,96)` ×11、`12:38:39.001 timed out fence`；
  - `12:38:44.685 Render::Server callback delayed by 2.87s`（loginwindow `_loginTransitionComplete` 12:38:41.615 → `calling show cursor` 被拖到 12:38:44.689，`loginIsComplete` 12:38:45.340）；
  - 之后 12:38:47、12:38:53–12:39:13、12:39:57、12:40:05–06 仍有 `timed out fence`，回调延迟 1.78 s / 7.85 s；
  - `12:40:27.118 PhxFB: zerocopy: head 0 FAULT TRIP! FAULT_STAT=0x00000001 FAULT_ADDR=0x0_08000000 -- auto-reverted to SSE`（与上游 **Issue #3** 完全同签名，当前 `debug.phxfb_zerocopy=0`，已自动回退 SSE）。
- 内核栈仍是 **PhxBringup Build 68**（`phx-build = 68`），而 PhxNativeMetal 已升到上游 v57（M14C，18,295,616 B，UUID `61EF659D…`，需 Build 77+ 配套）；上游最新为 `9cf7cda`（PhxBringup B79 + PhxS0ix v22.3.0）。白屏问题下一步优先验证：升级内核栈到 B77/B79，或先用 `/Users/Shared/gpu/zerocopy-off` 关闭 DCN 零拷贝做 A/B（Issue #3 的规避法）。
- `Patches/120hz/phxfb_vs_upstream.patch` 仍是 v1.1 时相对上游的差异；v1.2 增量以本目录 `phxfb_hidpi_300x190_mm.patch` 为准。

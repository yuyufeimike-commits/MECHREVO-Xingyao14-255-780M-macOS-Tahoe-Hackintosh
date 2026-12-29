# 16 · 内屏 300×190 mm HiDPI 与登录分辨率修复

> 2026-12-29 新增（v1.2）。对应上游 `lhdswl/mechrevo-wujie14-macos-tahoe` **Issue #4** 与提交 `d20ee21`（PhxAccel 300×190 mm HiDPI & race-free cold boot）。配套代码与安装包在 `Patches/hidpi/`，实测证据在 `evidence/20261229-hidpi-boot-1238.txt`。

## 1. 问题

- 开机 / 睡眠自动关机后的首次登录界面按 **2880×1800 @1x** 渲染（Apple logo 偏小、登录框字体 252pt 偏出屏幕），输密码后系统切回保存的桌面档位 **1440×900 @2x HiDPI**，触发一次 `2880×1800 → 1440×900` 显示重配。
- 2026-12-29 11:38 启动实测：WindowServer 做了两次重配 —— `11:38:09.282→14.019`（4.74 s）与 `11:38:29.701→39.477`（**9.78 s**）；期间 59 次 `synchronize timed out` / `timed out fence` / `Render::Server callback delayed`（最长 2.79 s），锁屏 UI 图层未画出，屏幕停在白/灰底护盾窗口（白屏）；Safari / 终端还会因坐标换算错位飞到 `Y=-870`。手动切分辨率仅 0.6–0.7 s。

## 2. 根因（与上游 Issue #4 一致）

| 层 | 问题 | 结果 |
|---|---|---|
| 驱动 `PhxAMDFB::getInformationForDisplayMode()` | 未填 `imageWidth` / `imageHeight`；native 模式没有 `kDisplayModeNativeFlag` | IOGraphics 只能按未知显示器默认 72 dpi 估算 |
| 显示覆盖 | 缺 `/Library/Displays/.../DisplayVendorID-756e6b6e/DisplayProductID-717` | 内屏身份 `unkn/0x717`；`2880/72=40"`、`1800/72=25"` → 对角约 47.2" |
| WindowServer 配置 | `com.apple.windowserver.plist`（系统级 + `ByHost`）残留 1x `2880×1800` 单屏条目 | 登录时仍可能选到 1x |
| OpenCore `config.plist` | `UEFI.Output.UIScale = 0` | boot.efi 的 Apple logo 阶段按 1x 画 |

面板物理尺寸是 **300×190 mm**（上游 `hardware-profile/panel_edid.bin`，约 243.8 dpi / 9.6 ppmm），与 72 dpi / 47" 完全对不上。

## 3. 修复内容

### 3.1 PhxAccel（`Patches/hidpi/phxfb_wujie14.cpp`，v1.2 最终版；相对 `Patches/120hz/phxfb_wujie14.cpp` 仅 4 处、diff 88 行）

1. 新增 `fPanelDimsValid`、`kPanelWidthMM=300`、`kPanelHeightMM=190`；
2. `getInformationForDisplayMode()`：`fPanelDimsValid` 时填 `info->imageWidth=300`、`info->imageHeight=190`，native 模式（`x<0`）置 `kDisplayModeNativeFlag`；
3. `start()` 判定条件：`fWidth==2880 && fHeight==1800 && ((fHTotal==3040 && fVTotal==1889) || (fHTotal==3080 && fVTotal==1920)) && !-phxnodims`（同时兼容本机开机 120Hz 的 `3080×1920` 与上游 `3040×1889`）；发布 `PhxFBPanelDimsMM`；日志改为 `modes: HiDPI=.. scaled=.. dualRefresh=.. dims=300x190mm (8 modes)`；
4. `measureRefresh()`：固定 `IOSleep(2000)` → 边沿同步快速测量（100 µs 轮询 OTG0 帧计数跳变，两点各锁存一次，误差 <0.09% @120Hz；`IOSleep(100)` 间隔，13 帧 / 108.5 ms 出结果；异常自动回退 2000 ms）。

不包含 detailed timing 补丁（它在 120Hz 下会破坏 HiDPI，见 Docs/04 §2.3）。启动参数 `-phxnodims` 可关闭尺寸上报。

### 3.2 显示覆盖 `DisplayProductID-717`（`Patches/hidpi/DisplayProductID-717`）

安装到 `/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-756e6b6e/DisplayProductID-717`：

- `DisplayVendorID=1970170734 (0x756e6b6e)`、`DisplayProductID=1815 (0x717)`、`DisplayProductName=Built-in Retina Display`、`IODisplayIsDigital=true`
- `DisplayHorizontalImageSize=300`、`DisplayVerticalImageSize=190`、`target-default-ppmm=9.6`、`IOGFlags=4`
- `DisplayPixelDimensions = 2880×1800`、`scale-resolutions` 17 档（含 1440×900@2x）

并执行 `defaults write /Library/Preferences/com.apple.windowserver DisplayResolutionEnabled -bool true`。

### 3.3 WindowServer 配置清理

`/Library/Preferences/com.apple.windowserver.plist`（`DisplayAnyUserSets`）与 `~/Library/Preferences/ByHost/com.apple.windowserver.*.plist`（`DisplaySets`）里删除残留 1x `2880×1800` 单屏条目（各 6 条），保留 `1440×900 @2x 120Hz` 单屏与多屏条目。

### 3.4 EFI `config.plist`

`UEFI.Output.UIScale` **0 → 2**（与上游模板一致），boot.efi 的 Apple logo 阶段按 2x 绘制；`Resolution=Max`、`ForceResolution=False` 不变。

### 3.5 安装 / 回滚

```bash
# 安装（root；仓库根目录执行，两种方式任选）
osascript -e 'do shell script "bash <仓库>/Patches/hidpi/install_hidpi_fix.sh > /Users/Shared/hidpi-fix.log 2>&1" with administrator privileges'
sudo bash Patches/hidpi/install_hidpi_fix.sh
# 回滚（root）：恢复旧 kext / AuxKC / plists / override / UIScale
sudo bash Patches/hidpi/rollback_hidpi_fix.sh
```

备份目录：`/Users/Shared/gpu/backup-pre-hidpi-<时间戳>`（软链 `backup-pre-hidpi-latest`）。构建配方：`Patches/phxaccel-build/build_phxaccel.sh` 已指向 `../hidpi/phxfb_wujie14.cpp`；新二进制 UUID **`B36D8116-1769-3B37-ADD3-9926A05F83D7`**（410,528 B）。

## 4. 实测结果（2026-12-29 12:38 重启）

```text
12:38:24.098 PhxFB: vtotal120: OTG0 V_TOTAL 3840 -> 1920 ...
12:38:24.206 PhxFB: refresh: OTG0 3080x1920 totals, 13 frames in 108529 us -> 120.000 Hz
12:38:24.206 PhxFB: modes: HiDPI=1 scaled=1 dualRefresh=1 dims=300x190mm (8 modes)
12:38:31.931 WindowServer: CGXDisplaysWillReconfigure
12:38:34.006 WindowServer: CGXDisplaysDidReconfigure / Reconfiguration finished
12:38:34.007 WindowServer: Metal compositor activated.
```

| 指标 | v1.1（11:38 启动） | v1.2（12:38 启动） |
|---|---|---|
| `PhxFB: modes` | 无 dims | **`dims=300x190mm`** |
| 开机 `measureRefresh` | 2000 ms（固定 IOSleep） | **108.5 ms**（13 帧 → 120.000 Hz） |
| 登录阶段显示重配 | 4.74 s + **9.78 s** | **2.075 s**（`31.931→34.006`，一次正常 mode set `0x0→0x1`） |
| 锁屏/登录窗口 | 2880×1800 @1x（字体 252pt） | **1440×900**（`IASPShieldWindow {{0,0},{1440,900}}`） |
| 当前显示 | 1440×900 px 2880×1800，识别成 47" | `1440x900 px=2880x1800`、**`299.8x189.7 mm`**、120.0 Hz |

验证：`bash Patches/hidpi/verify-hidpi.sh` 或
`system_profiler SPDisplaysDataType`、`log show --last boot --predicate 'eventMessage CONTAINS "PhxFB: modes"'`。

## 5. 仍未解决（不要当成已修好）

- **开机首次锁屏白屏**：12-29 12:38 重启后依旧存在。分辨率重配已从 9.78 s 降到 2.08 s，但 WindowServer 在登录过渡仍出现 CoreAnimation 停顿：
  - `12:38:38.656–38.979 synchronize timed out for ad84b68b with (96,96)` ×11、`12:38:39.001 timed out fence`；
  - `12:38:44.685 Render::Server callback delayed by 2.87s`（`loginwindow _loginTransitionComplete` 12:38:41.615 → `calling show cursor` 12:38:44.689，`loginIsComplete` 12:38:45.340）；
  - 12:38:47、12:38:53–12:39:13、12:39:57、12:40:05–06 仍有 `timed out fence`，回调延迟 1.78 s / 7.85 s；
  - `12:40:27.118 PhxFB: zerocopy: head 0 FAULT TRIP! FAULT_STAT=0x00000001 FAULT_ADDR=0x0_08000000 -- auto-reverted to SSE`（与上游 **Issue #3** 同签名；现 `debug.phxfb_zerocopy=0`）。
- 当前内核栈仍是 **PhxBringup Build 68**（`phx-build = 68`），而 12-29 已把 PhxNativeMetal 升到上游 v57（M14C，18,295,616 B，UUID `61EF659D…`，配套要求 Build 77+）；上游最新 `9cf7cda` = PhxBringup B79 + PhxS0ix v22.3.0。下一步：升级内核栈（B77/B79）或先用 `/Users/Shared/gpu/zerocopy-off` 关 DCN 零拷贝做 A/B。
  - **v1.3 更新**：已升级到 PhxBringup B79 + PhxS0ix v22.3.0 + NVMTL v62 + `irq-fence=1`，白屏消失、重配 0.10 s；详见 [Docs/17](17-内核栈升级与锁屏白屏修复.md)。

## 6. 回滚

- 一键：`sudo bash Patches/hidpi/rollback_hidpi_fix.sh`（从 `backup-pre-hidpi-latest` 恢复旧 `PhxAccel.kext` / AuxKC / WindowServer plist / `DisplayProductID-717` / EFI `UIScale`）。
- 手工：用 v1.1 的 `Components/PhxAccel.kext`（UUID `540D196C…`）覆盖 `/Library/Extensions/PhxAccel.kext` → 删 `DisplayProductID-717` → 还原 WindowServer plist → EFI `UIScale=0` → `sudo /Users/Shared/gpu/kinst.sh` → 重启。

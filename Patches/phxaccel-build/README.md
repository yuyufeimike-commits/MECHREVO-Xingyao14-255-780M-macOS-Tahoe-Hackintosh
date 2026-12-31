# 重建 PhxAccel.kext

`Components/PhxAccel.kext` 的源码来自上游 `lhdswl/mechrevo-wujie14-macos-tahoe`，叠加了本仓库的 120Hz、亮度与 300×190 mm HiDPI 补丁（v1.2）。重建需要：

1. `luuumi-dev/nullarc` 源码（提供 `src/phxaccel` 与 `src/amd` 构建骨架）
2. MacKernelSDK（可从 Acidanthera 获取）
3. 本目录文件 + `../hidpi/phxfb_wujie14.cpp`（v1.2 最终版；`../120hz/` 为 v1.1 快照）

## 文件

| 文件 | 说明 |
|---|---|
| `../hidpi/phxfb_wujie14.cpp` | v1.2 最终版 phxfb（120Hz + DPCD 亮度 + probe v2 + reprobe + 300×190 mm dims/NativeFlag/快速刷新率测量）；v1.1 快照见 `../120hz/phxfb_wujie14.cpp`，差异见 `../hidpi/phxfb_hidpi_300x190_mm.patch` |
| `nvrm_accel_wujie14.cpp` | 上游最新（未修改） |
| `phxagdc_wujie14.cpp` | 上游最新（未修改） |
| `phxscale_tables_wujie14.h`、`phx_smu_pm.h`、`phx_panel_timing.h` | 上游头文件 |
| `build_phxaccel.sh` | 自动组装构建树并调用 `build.sh` |
| `LICENSE` / `NOTICE` / `LICENSES/` | 上游许可证（含 PolyForm Noncommercial 1.0.0 与 Required Notice） |

## 构建

```bash
bash Patches/phxaccel-build/build_phxaccel.sh <nullarc-src目录> <MacKernelSDK目录> /tmp/phxbuild-out
# 产物：/tmp/phxbuild-out/tree/src/phxaccel/build/PhxAccel.kext
```

安装：

```bash
sudo cp -Rp /Library/Extensions/PhxAccel.kext /Users/Shared/gpu/backup-PhxAccel-$(date +%Y%m%d-%H%M%S)/
sudo cp /tmp/phxbuild-out/tree/src/phxaccel/build/PhxAccel.kext/Contents/MacOS/PhxAccel /Library/Extensions/PhxAccel.kext/Contents/MacOS/PhxAccel
sudo chown root:wheel /Library/Extensions/PhxAccel.kext/Contents/MacOS/PhxAccel
sudo codesign --force --sign - /Library/Extensions/PhxAccel.kext
sudo codesign --verify --strict /Library/Extensions/PhxAccel.kext
sudo /Users/Shared/gpu/kinst.sh
sudo reboot
```

## 注意

- 只替换 `Contents/MacOS/PhxAccel`，保留现有 `Info.plist`（含 VCN/AV1 等 personality 键）。
- 重启后首次开机等待 90–120 秒再操作。
- 本目录源码受 PolyForm Noncommercial 1.0.0 约束，不得商用。

# VCN 4.0.2 并发卡死与 decode-only（仅硬解）方案

本目录记录星耀14 255（Radeon 780M，VCN 4.0.2 Unified Ring）上定位到的 **硬解 + 硬编并发卡死** 问题、默认规避方案与验证工具。

## 1. 现象与根因（已确凿复现）

- 触发场景：Photos 导出 H.264（`VideoConversionService`，1280×800），以及用 `AVAssetReader` 硬解 + `AVAssetWriter` 硬编并发转码 60 帧。
- 结果：VCN 超时卡死，日志出现 `H264 VCN encode err rc=-536870184`，输出 0 字节；此后所有硬解/硬编都失效，只能重启恢复。
- 卡死时内核状态：
  - `debug.phxvcn=1`（仍显示已加载，无法热复位）
  - `debug.phxvcn_stat`：`stuck=1 (times 1)`、`UVD_POWER_STATUS 0x104`、`UVD_STATUS 0x46`、`RPTR 0x140 / WPTR 0x380`、`longest pending 10000 ms`
  - `debug.phxmmvm_stat`：`bad 0x0`、`fault status 0x00e43b5d`
- 单独硬解（4K AV1 10bit、H.264）正常；单独硬编正常；**并发**（同一进程同时解 + 编，或系统转码服务）会卡死。
- 干净启动对照：`debug.phxvcn_stat` 健康（`stuck 0`、`UVD_POWER_STATUS 0x105`、`RPTR=WPTR`）；`debug.phxmmvm_stat` 为 `bad 0x0`、`fault status 0x00000000`。因此 `fault status` 非零是有效故障信号。

## 2. 规避方案：`ctl/vcn=decode`

`phxcppcd` 每 2 秒读取 `/Users/Shared/gpu/ctl/vcn`：

| 取值 | 生成/删除的标记 | 效果 |
|---|---|---|
| `decode`（默认推荐） | 删除 `phxva-off`，创建 `/Library/GPUBundles/phxva-no-enc` | 保留 PhxVADriver 硬解（H.264/HEVC/VP9/AV1）；VideoToolbox 硬编不可用，自动回退软件编码（AVAssetWriter / VTEncoderXPCService 正常完成，不卡死 VCN） |
| `full` | 两个标记都删除 | 硬解+硬编全开；**不要同时硬解+硬编**（Photos 导出/转码会卡死 VCN） |
| `off` | 创建 `phxva-off` | 暂停 VCN（全部软解） |

切换后 `phxcppcd` 会 `killall VTDecoderXPCService VTEncoderXPCService` 让新策略立即生效（约 2 秒），无需重启。

命令：

```bash
echo decode > /Users/Shared/gpu/ctl/vcn   # 仅硬解（默认）
echo full   > /Users/Shared/gpu/ctl/vcn   # 硬解+硬编（注意并发风险）
echo off    > /Users/Shared/gpu/ctl/vcn   # 暂停 VCN
```

`星耀14Bar` 的 VCN 体检会识别 `phxva-no-enc` 并显示“仅硬解（硬编已禁用，防并发卡死）”；卡死时显示“内核卡死=N（需重启恢复硬解）”。

## 3. 实测结果（2026-12-27，重启后）

| 测试 | 结果 |
|---|---|
| decode-only：4K AV1 10bit 硬解 300 帧 | 2.833s，VCN submits 6→308，`vcn-live` = `DEC AV1 3840x2160 bd=10`，`stuck=0` |
| decode-only：H.264 硬解 60 帧 | 0.329s，submits 370→432（+62），`stuck=0` |
| decode-only：H.264 单独编码 60 帧 | 成功（软件回退），输出 916,737 字节，VCN submits 308→308（无硬编提交） |
| decode-only：硬解+编码并发转码 60 帧 | 成功，输出 921,730 字节；解码走 VCN（308→370，+62），编码走软件；`stuck=0`，MMHUB `fault status=0x0`、`bad=0x0` |
| full 模式：同一并发转码 | 立刻 `stuck=1`、`fault status 0x00e43b5d`、输出 0 字节（已复现） |

结论：`decode` 模式在保留全部硬解能力（含 4K AV1 10bit）的同时，彻底规避当前并发卡死；代价是硬件编码改为 CPU 软件编码（速度较慢、CPU 占用更高）。

## 4. 验证工具

- `vt_test.swift` / `vt_test`（x86_64 预编译）：支持 `decode <file>`、`encode <out.mp4> [sec]`、`transcode <in> <out.mp4>`。
- `verify-vcn.sh`：一键验证脚本，自动识别当前模式；`decode` 模式下会跑编码回退 + 并发转码并检查 `stuck=0`；`full` 模式下只做解码测试，避免触发卡死。

```bash
# 基本验证（可加 4K AV1 视频路径）
bash Patches/vcn-decode-only/verify-vcn.sh
bash Patches/vcn-decode-only/verify-vcn.sh "/path/to/4k_av1_10bit.mp4"

# 手动测试
Patches/vcn-decode-only/vt_test decode "/path/to/4k_av1_10bit.mp4"
Patches/vcn-decode-only/vt_test encode /tmp/t_h264.mp4 2
Patches/vcn-decode-only/vt_test transcode /tmp/t_h264.mp4 /tmp/t_transcode.mp4
```

## 5. 卡死后的恢复

VCN 卡死后 `debug.phxvcn` 仍为 1，当前 `phxcppcd` 的 `repair-vcn` 无法热复位（仓库版 `phxcppcd.sh` 已改为检测到 `stuck>0` 时明确报告“需重启”，不再误报 ok）。**唯一恢复方式：重启系统。**

重启后确认：

```bash
sysctl debug.phxvcn_stat | grep -o 'stuck [0-9]*'
sysctl debug.phxmmvm_stat | grep -o 'fault status 0x[0-9a-f]*'
cat /Users/Shared/gpu/ctl/vcn
```

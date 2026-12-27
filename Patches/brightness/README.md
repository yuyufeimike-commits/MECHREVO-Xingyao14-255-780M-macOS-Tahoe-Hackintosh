# 亮度调节补丁与工具

详见 [Docs/05-亮度调节.md](../../Docs/05-亮度调节.md)。

## 文件

| 文件 | 说明 |
|---|---|
| `phxfb_wujie14-dpcdbl-v5.cpp` | 历史快照：仅含 DPCD 亮度 + probe v2（60Hz 时期，v5）。最终版已合并进 `Patches/120hz/phxfb_wujie14.cpp` |
| `dpcddump` | 读取 DPCD 0x320/0x326/0x32A 毫尼特原始值（需 root/PhxBringup） |
| `验证亮度修复.command` | 交互式验证脚本（拖动滑块/按 F1/F2；其中 PhxAccel UUID 检查为旧版 `2C059388…`，当前最终版为 `540D196C…`，该项可能报旧版，其余检查有效） |
| `回滚亮度修复.command` | 早期回滚脚本：恢复到 probe 修复前的 kext 与 config，**会同时去掉 120Hz 与 F1/F2**，仅作参考，不建议直接运行 |

## 核心要点

- ATNA40HQ01 忽略 DCN PWM（DPCD `0x702` bit0=0），亮度走 AMD AUX DPCD：
  - `0x320..0x323` = 毫尼特（0..400000）
  - `0x32E=1`（手动/HDR 控制）、`0x32F=1`（使能）
  - `0x326..0x329` / `0x32A..0x32D` = 面板回报平均/峰值（只读）
- `brightness-probe` 与 `linear-brightness-probe` 两个 probe key 使 AppleBacklightDisplay/控制中心滑块工作。
- `BrightnessKeys.kext 1.0.3` + `SSDT-PHXBKL.aml` + `SSDT-ALIB.aml` 支持 F1/F2。
- 软件遮罩 `亮度滑块.app` 已弃用（非硬件背光）。

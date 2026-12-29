# 13 · 电源适配器（ACAD/ALIB）与功耗墙（SSDT-ALIB rev5）

> 2026-12-28。对应工作区 `acad-fix/`（README 有逐版过程与原始日志）。
> 结论：**AC 适配器识别已修复（pmset = AC Power）；Fn+X 可在 15W（平衡）/ 28W（性能）之间切换，开机默认 28W**。

## 1. 现象

- 适配器一直插着，但 macOS 一直显示 `Battery Power`：`ioreg AppleSmartBattery` → `ExternalConnected=No`、`Amperage=0`；`pmset -g log` 最后一条 `Using AC` 停在 2026-12-26 18:56。
- 内核日志每 60 秒：
  `ACPI Error: Method parse/execution failed [\_SB.ALIB] ... AE_AML_NO_RETURN_VALUE` → `[\_SB.ACAD._PSR] ... AE_AML_NO_RETURN_VALUE`。

## 2. 根因

- 固件 `SSDT-1` 的 `Method (ALIB, 2)` 在 `Arg0==0x01` 时 `Local1 = A026(Local0)`，而 `A026` 没有 `Return` → ACPICA 报 `AE_AML_NO_RETURN_VALUE`。
  `ACAD._PSR` 第一次读 AC 状态（`ACDC` 初值 0xFF）就调 `ALIB(One, XX00)` → `_PSR` 失败、`ACDC` 永不更新。
- EFI 里本来就有 `SSDT-ALIB.aml`（OEM `DRIP ALIBFIX`），想重定义 `\_SB.ALIB` 在 Darwin 下绕过，
  但 `config.plist` **没有**把固件 ALIB 改名的 ACPI Patch → 加载时 `AE_ALREADY_EXISTS [ALIB]`（启动日志 “2 table load failures”），新 ALIB 从未生效。

## 3. 修复（2 处，ESP `EFI/OC/`）

1. **`config.plist → ACPI → Patch` 新增**（Enabled）：
   `Find = 14 42 5D 'ALIB' 02` → `Replace = 14 42 5D 'XLIB' 02`，`Count = 1`，`TableSignature = SSDT`。
   把固件 SSDT-1 的 `ALIB` 改名 `XLIB`，新 SSDT-ALIB 才能加载。
2. **`ACPI/SSDT-ALIB.aml`（ALIBFIX rev 5，364 字节，OEM `DRIP`/`ALIBFIX`）**，源码 `ACPI/SSDT-ALIB.dsl`：

| 调用 | Darwin 下行为 |
|---|---|
| `ALIB(0x01, …)` | `Return (Zero)`（AC 检测 `_PSR` 不再报错） |
| `ALIB(0x0C, DPTI)` 的 MSID `0x05/0x06/0x07` | 写 DPTC 三档（SPL/FPPT/SPPT）：`ALF0==0` 时一律写 Performance 值 **28000/45000/35000 mW**（直接调 `\_SB.A018(0x14/0x15/0x16, …)`，绕开 A032 无返回值路径）；看到 Performance SPL 请求值 `0x6D60` 后置 `ALF0=1`，之后完全按 EC 请求值写 |
| 其他 | 原样转发 `XLIB` |

- `ALF0` 的效果：**开机默认 Performance（28W）**；用户按一次 Fn+X（EC `_Q16` → `THMM(FTVL)` → `ALIB(0x0C)`）后交还 EC：Balance 15000/30000/25000 ↔ Performance 28000/45000/35000 来回切。
- `config.plist` 无需其他改动（Kernel/DeviceProperties 不动）。

## 4. 验证（2026-12-28，逐版）

| 版本 / 时间 | 结果 |
|---|---|
| rev3 14:17 | 只写进 1/3（SPL）→ 实测 3.56–3.77 GHz / ~25W（被 Balance 的 SPPT 25000 卡住） |
| rev4 15:12 重启 | `AE_AML_NO_RETURN_VALUE` 0 条、`ACAD._PSR` 0 条；16 线程 8 核 3.68–3.82 GHz、socket 23–34W（avg ~26W） |
| **rev5 15:59 重启** | `ALIBFIX rev 5` 加载；按 Fn+X → `debug.phx_pm_socket_mw_avg` 15011（15W），16 线程 2.60–2.75 GHz / 12.7–16.9W / 42–43℃；再按回 28W 档（3.68–3.82 GHz / ~26W / 52–54℃）。**AC 全程 `AC Power`**。 |

- 注意：`/Users/Shared/gpu/phxctl/phxctl smu` 与 `debug.phx_cppc_max/min` root 也被拒，**用户态没有别的功耗杠杆**；DPTC 只能在开机由 SSDT 决定 → 这就是 rev5 必须塞进 ACPI 的原因。
- 副作用：rev5 的无条件 Performance 只到第一次 Fn+X 之前；之后完全跟 EC。合盖/重启后回到 `ALF0=0`（28W）。

## 5. 回滚

- 恢复 `EFI/OC/ACPI/SSDT-ALIB.aml.bak-*`（任一份旧版，或删除 `SSDT-ALIB.aml`），并停用 `config.plist → ACPI → Patch` 里 `ALIB → XLIB` 这一条；重启。
- 只回滚功耗墙（保留 AC 修复）：把 rev2/rev3 的 `SSDT-ALIB.aml.bak-alib3-*` 拷回即可。

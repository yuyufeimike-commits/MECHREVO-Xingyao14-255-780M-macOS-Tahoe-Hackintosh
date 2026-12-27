# 蓝牙说明

详见 [Docs/07-蓝牙.md](../../Docs/07-蓝牙.md)。

- EFI 驱动：`IntelBluetoothFirmware 2.5.3` + `BlueToolFixup 2.7.2`（`IntelBTPatcher` 禁用，让位给 `BTLEAdvFixup`）。
- AirPods“一连就断”通常是旧配对密钥不匹配（`STATUS 705` / `NO_KEYS_FOR_PEER`），不是驱动问题：
  1. Mac 蓝牙设置里忽略该耳机；
  2. 耳机开盖双击正面按钮直到白灯闪烁；
  3. 重新配对连接。
- `蓝牙-重配对.command` 是当时使用的辅助脚本（可查看/执行上述步骤，按提示操作）。
- 若需抓日志：`log stream --predicate 'subsystem == "com.apple.bluetooth"'` 或参考上游 `fix_bluetooth.sh`。

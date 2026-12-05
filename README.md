# PeriBar

原生 macOS 菜单栏外设电量工具。SwiftUI + IOKit，无后台辅助服务。

## 运行

用 Xcode 打开 `PeriBar.xcodeproj`，选择 PeriBar / My Mac，按 ⌘R。
最低支持 macOS 14。应用只出现在菜单栏，点击键盘或鼠标电量图标展开面板。

- G502 X LIGHTSPEED：通过罗技 HID++ 2.0 读取电量和充电状态，每分钟刷新，也可手动刷新。
- 未响应时保留上次电量并标注“上次读数”；最近读数和刷新时间保存在本地，重启后自动恢复。
- Q6 Max：配合 `yg503_peribar` 固件，经 2.4G 接收器主动上报电量和充电状态。每 5 秒上报一次，初始采样完成前显示“正在采样电量”。
- 菜单栏以环形进度图标分别显示键盘和鼠标电量，点击任一图标展开面板查看详情和上次刷新时间；键盘超过 20 秒未上报时标记上次读数。

应用只打开罗技和渴创的厂商专用 HID collection，不独占设备，不监听普通按键或鼠标事件。
当前为直接分发/本机开发配置，未启用 App Sandbox，以便访问厂商 HID 接口。
读取失败时移动鼠标唤醒，再点击刷新；检查接收器连接及其他设备工具占用。

## 通信验证

```sh
xcrun swiftc -module-cache-path /private/tmp/PeriBar-swift-cache \
  PeriBar/DeviceBattery.swift PeriBar/LogitechBatteryReader.swift \
  Tools/BatteryProbe/main.swift -o /private/tmp/peribar-probe
/private/tmp/peribar-probe
```

先验证电池报告解析，再尝试读取真实设备。设置 `PERIBAR_HID_TRACE=1` 可输出专用 HID 接口通信日志。
首次连接通过设备名确认 G502 X，再动态查询 0x1004 功能索引，避免硬编码固件功能索引。
读数来源为鼠标上报，不根据使用时长估算。休眠时可能无法查询。

## Q6 Max 实验固件

独立 `yg503_peribar` 配置和 Mac 端诊断工具见 [Firmware/README.md](Firmware/README.md)。已实机确认 Keychron Link（3434:D030）能透传主动电量上报，无需修改接收器固件。App 只接收无线接收器的电量报告，避免把 USB 镜像误认为无线透传成功。

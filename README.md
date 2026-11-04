# PeriBar

原生 macOS 菜单栏外设电量工具。SwiftUI + IOKit，无后台辅助服务。

## 运行

用 Xcode 打开 `PeriBar.xcodeproj`，选择 PeriBar / My Mac，按 ⌘R。
最低支持 macOS 14。应用只出现在菜单栏，点击鼠标图标展开面板。

- G502 X LIGHTSPEED：通过罗技 HID++ 2.0 读取电量和充电状态，每分钟刷新，也可手动刷新。
- 未响应时保留上次电量并标注状态；菜单栏百分比后的圆点代表上次读数。
- Q6 Max：暂未接入，显示“等待固件支持”，不展示估算或模拟电量。

应用只打开罗技厂商专用 HID collection，不独占设备，不监听普通按键或鼠标事件。
当前为直接分发/本机开发配置，未启用 App Sandbox，以便访问厂商 HID 接口。
读取失败时移动鼠标唤醒，再点击刷新；检查接收器连接及其他设备工具占用。

## 通信验证

```sh
xcrun swiftc -module-cache-path /private/tmp/PeriBar-swift-cache \
  PeriBar/BatteryStore.swift PeriBar/LogitechBatteryReader.swift \
  Tools/BatteryProbe/main.swift -o /private/tmp/peribar-probe
/private/tmp/peribar-probe
```

先验证电池报告解析，再尝试读取真实设备。设置 `PERIBAR_HID_TRACE=1` 可输出专用 HID 接口通信日志。
首次连接通过设备名确认 G502 X，再动态查询 0x1004 功能索引，避免硬编码固件功能索引。
读数来源为鼠标上报，不根据使用时长估算。休眠时可能无法查询。

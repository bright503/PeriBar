# Q6 Max 电量通道验证（实验阶段）

目标：先验证 Q6 Max 是否能把主动发送的 Raw HID 报告通过原有 2.4G 接收器交给 Mac。
已在 Q6 Max ANSI Encoder + Keychron Link（3434:D030）上实机确认 2.4G 主动上报成功，无需修改接收器固件。

## 配置

`keyboards/keychron/q6_max/ansi_encoder/keymaps/yg503_peribar` 是从现有 `yg503` 配置复制的独立配置，保留 Apple Fn/Globe、旋钮、按键布局和锁屏处理。
不修改原 QMK 仓库和原 `yg503` 配置。

新增内容：
- 2.4G 已连接且主控处于运行状态时，每 5 秒上报一次。
- Fn+B 除显示灯光电量外，还尝试立即发送一次。
- 不复位休眠计时，不改变原休眠策略；键盘休眠期间不保证有新数据。
- 如在 2.4G 模式插入 USB 线，额外向有线 HID 接口镜像同一份报告，便于区分接收器限制与固件问题。
- 等启动电压采样完成后才标记读数有效；充电时电压受充电过程影响，百分比仅作参考。
- 该版本尚不支持切换到纯 Cable 模式后独立刷新电量。

## 编译

需要已有的 Keychron QMK 仓库，以及包含 newlib 标准库的完整 ARM 工具链。
在 PeriBar 目录执行：

```sh
Tools/build-q6max.sh /Volumes/code/CLionProjects/qmk_firmware
```

生成文件位于 `Firmware/keychron_q6_max_ansi_encoder_yg503_peribar.bin`。
脚本只编译，不刷写。原固件 `.bin` 应保留，用于必要时恢复。
已使用 `qmk compile` 自动选择的 QMK 完整工具链（ARM GCC 15.2.0）编译通过。
Homebrew 的独立 ARM GCC 缺少 newlib；请通过本脚本或 `qmk compile` 编译，而非直接调用该版本 GCC。

## Mac 端验证

```sh
xcrun swiftc -module-cache-path /private/tmp/PeriBar-swift-cache \
  PeriBar/DeviceBattery.swift PeriBar/LogitechBatteryReader.swift \
  PeriBar/KeychronTelemetry.swift Tools/KeychronProbe/main.swift \
  -o /private/tmp/peribar-keychron-probe
/private/tmp/peribar-keychron-probe --self-test
/private/tmp/peribar-keychron-probe 20
```

完成固件编译后，用你现有的刷写方法刷入对应 Q6 Max ANSI Encoder 固件。
将键盘拨到 2.4G、插入接收器，移动/敲击键盘唤醒，然后运行监听工具并按 Fn+B。
监听只打开 VID 0x3434 的厂商专用 HID 集合，不读取标准键盘按键报告。
正常应显示 Q6 Max 电量、电压、充电状态和递增序号。
若 2.4G 无报告，在保持 2.4G 档位的情况下再接 USB 线，比较有线镜像是否有报告。
App 已接入该协议；只采信接收器上报，等待初始电量采样完成后展示读数。

## 协议 v1

32 字节，必要时 HID 层可带一个额外的前导 0 Report ID。

| 字节 | 含义 |
|---|---|
| 0–4 | A4 50 42 01 06：标识、版本 1、Q6 Max |
| 5 | bit0：电压初始采样完成且处于合理范围 |
| 6 | 0–100 百分比 |
| 7–8 | 毫伏电压，小端 |
| 9 | 0 放电，1 充电，2 已满，3 未知 |
| 10–11 | 序号，小端，允许回绕 |
| 12 | 4：2.4G |
| 13–31 | 保留为 0 |

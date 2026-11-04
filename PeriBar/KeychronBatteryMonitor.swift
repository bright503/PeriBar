import Foundation
import IOKit.hid

// All manager, channel, buffer, and UI event access stays on the main run loop.
// The keyboard pushes reports; this monitor never sends commands to it.
@MainActor
final class KeychronBatteryMonitor {
    enum Event {
        case reading(BatteryReading)
        case warmingUp
        case unavailable(String)
    }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let onEvent: (Event) -> Void
    private var channels: [IOHIDDevice: KeychronInputChannel] = [:]
    private var timer: Timer?
    private var lastReportAt: Date?
    private var startedAt = Date()

    init(onEvent: @escaping (Event) -> Void) { self.onEvent = onEvent }

    func start() {
        guard timer == nil else { return }
        // Listen only to Keychron Link's vendor collection, so a cable mirror
        // cannot accidentally count as a working 2.4G battery connection.
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: 0x3434,
            kIOHIDProductIDKey: 0xD030,
            kIOHIDDeviceUsagePageKey: 0xFF60
        ] as CFDictionary)
        rescan()
        timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.rescan() }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func rescan() {
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        for device in Array(channels.keys) where !devices.contains(device) {
            channels.removeValue(forKey: device)?.close()
        }
        for device in devices where channels[device] == nil {
            let channel = KeychronInputChannel(device: device) { [weak self] bytes in
                guard let self, let telemetry = KeychronTelemetry.decode(bytes) else { return }
                self.lastReportAt = .now
                if telemetry.isValid {
                    self.onEvent(.reading(BatteryReading(percent: telemetry.percent,
                                                        charge: telemetry.charge, date: .now)))
                } else {
                    self.onEvent(.warmingUp)
                }
            }
            if channel.open() {
                channels[device] = channel
                startedAt = .now
            }
        }
        if devices.isEmpty {
            lastReportAt = nil
            onEvent(.unavailable("未连接 Keychron 2.4G 接收器"))
        } else if channels.isEmpty {
            lastReportAt = nil
            onEvent(.unavailable("无法访问接收器，请检查设备占用或访问权限"))
        } else if let lastReportAt {
            if Date().timeIntervalSince(lastReportAt) > 20 {
                onEvent(.unavailable("键盘休眠、未连接或暂未响应"))
            }
        } else {
            onEvent(.unavailable(Date().timeIntervalSince(startedAt) > 20
                                 ? "未收到电量报告，请确认测试固件和 2.4G 模式"
                                 : "等待键盘上报电量…"))
        }
    }
}

@MainActor
private final class KeychronInputChannel {
    private let device: IOHIDDevice
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private let onReport: ([UInt8]) -> Void

    init(device: IOHIDDevice, onReport: @escaping ([UInt8]) -> Void) {
        self.device = device
        self.onReport = onReport
    }
    deinit { buffer.deallocate() }

    func open() -> Bool {
        guard IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return false }
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, result, _, _, _, bytes, count in
            guard let context, result == kIOReturnSuccess else { return }
            // This callback is scheduled exclusively on CFRunLoopGetMain().
            MainActor.assumeIsolated {
                let channel = Unmanaged<KeychronInputChannel>.fromOpaque(context).takeUnretainedValue()
                channel.onReport(Array(UnsafeBufferPointer(start: bytes, count: count)))
            }
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        return true
    }

    func close() {
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, nil, nil)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }
}

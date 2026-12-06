import Foundation
import IOKit.hid

// Open only vendor HID collections; never seize standard mouse/keyboard input.
final class LogitechBatteryReader {
    private struct CachedTarget {
        let locationID: Int?
        let productID: Int?
        let usagePage: Int?
        let slot: UInt8
        let batteryIndex: UInt8

        func matches(_ device: IOHIDDevice) -> Bool {
            LogitechBatteryReader.intProperty(device, kIOHIDLocationIDKey) == locationID &&
            LogitechBatteryReader.intProperty(device, kIOHIDProductIDKey) == productID &&
            LogitechBatteryReader.intProperty(device, kIOHIDPrimaryUsagePageKey) == usagePage
        }
    }

    private final class TargetCache: @unchecked Sendable {
        private let lock = NSLock()
        private var target: CachedTarget?

        func get() -> CachedTarget? {
            lock.lock()
            defer { lock.unlock() }
            return target
        }

        func set(_ newValue: CachedTarget?) {
            lock.lock()
            defer { lock.unlock() }
            target = newValue
        }
    }

    private static let cache = TargetCache()

    static func poll() -> PollResult {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matches: [[String: Any]] = [0xFF00, 0xFF43].map {
            [kIOHIDVendorIDKey: 0x046D, kIOHIDDeviceUsagePageKey: $0]
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        guard !devices.isEmpty else {
            cache.set(nil)
            return .unavailable("未找到罗技接收器")
        }

        if let cached = cache.get(),
           let device = devices.first(where: { cached.matches($0) }) {
            let channel = HIDChannel(device: device)
            if channel.open() {
                defer { channel.close() }
                if let reply = channel.request(slot: cached.slot, feature: cached.batteryIndex, function: 1),
                   let reading = HIDPPBattery.decode(reply) {
                    return .reading(reading)
                }
            }
            cache.set(nil)
        } else if cache.get() != nil {
            cache.set(nil)
        }

        var opened = false
        for device in devices {
            let channel = HIDChannel(device: device)
            guard channel.open() else { continue }
            opened = true
            defer { channel.close() }
            for slot: UInt8 in [1, 2, 3, 0xFF] {
                guard let nameIndex = channel.feature(0x0005, slot: slot),
                      let name = channel.deviceName(feature: nameIndex, slot: slot),
                      name.uppercased().contains("G502"), name.uppercased().contains("X"),
                      let batteryIndex = channel.feature(0x1004, slot: slot),
                      let reply = channel.request(slot: slot, feature: batteryIndex, function: 1),
                      let reading = HIDPPBattery.decode(reply)
                else { continue }
                cache.set(CachedTarget(
                    locationID: intProperty(device, kIOHIDLocationIDKey),
                    productID: intProperty(device, kIOHIDProductIDKey),
                    usagePage: intProperty(device, kIOHIDPrimaryUsagePageKey),
                    slot: slot,
                    batteryIndex: batteryIndex
                ))
                return .reading(reading)
            }
        }
        return .unavailable(opened ? "鼠标休眠、未连接或暂未响应" : "无法访问接收器，请检查设备占用或访问权限")
    }

    private static func intProperty(_ device: IOHIDDevice, _ key: String) -> Int? {
        (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue
    }
}

enum HIDPPBattery {
    static func decode(_ report: [UInt8], now: Date = .now) -> BatteryReading? {
        guard report.count >= 7, [0x10, 0x11].contains(report[0]), report[4] <= 100 else { return nil }
        let state: ChargeState
        switch report[6] {
        case 0: state = .discharging
        case 1, 2: state = .charging
        case 3: state = .full
        default: state = .unknown
        }
        return BatteryReading(percent: Int(report[4]), charge: state, date: now)
    }
}

private final class HIDChannel {
    let device: IOHIDDevice
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var response: [UInt8]?
    private var expected: (slot: UInt8, feature: UInt8, command: UInt8)?
    private var failed = false
    private var softwareID: UInt8 = 1
    private let trace = ProcessInfo.processInfo.environment["PERIBAR_HID_TRACE"] == "1"

    init(device: IOHIDDevice) { self.device = device }
    deinit { buffer.deallocate() }

    func open() -> Bool {
        guard IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return false }
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, result, _, _, reportID, bytes, count in
            guard let context, result == kIOReturnSuccess else { return }
            let channel = Unmanaged<HIDChannel>.fromOpaque(context).takeUnretainedValue()
            var report = Array(UnsafeBufferPointer(start: bytes, count: count))
            if report.first != UInt8(truncatingIfNeeded: reportID) {
                report.insert(UInt8(truncatingIfNeeded: reportID), at: 0)
            }
            channel.receive(report)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        return true
    }

    func close() {
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, nil, nil)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private func receive(_ report: [UInt8]) {
        if trace { print("RX", report.map { String(format: "%02X", $0) }.joined(separator: " ")) }
        guard let expected, report.count >= 7, report[1] == expected.slot else { return }
        if (report[2] == 0xFF || report[2] == 0x8F),
           report[3] == expected.feature, report[4] == expected.command {
            // A BUSY acknowledgement may precede the real response.
            if report[5] != 0x08 { failed = true }
            return
        }
        if report[2] == expected.feature, report[3] == expected.command {
            response = report
        }
    }

    func request(slot: UInt8, feature: UInt8, function: UInt8, params: [UInt8] = []) -> [UInt8]? {
        guard params.count <= 3 else { return nil }
        softwareID = softwareID % 15 + 1
        let command = function << 4 | softwareID
        expected = (slot, feature, command)
        defer { expected = nil }
        response = nil
        failed = false
        var report: [UInt8] = [0x10, slot, feature, command] + params
        report += Array(repeating: 0, count: 7 - report.count)
        if trace { print("TX", report.map { String(format: "%02X", $0) }.joined(separator: " ")) }
        let result = report.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0x10, $0.baseAddress!, $0.count)
        }
        guard result == kIOReturnSuccess else {
            if trace { print("SetReport error:", result) }
            return nil
        }
        let deadline = Date().addingTimeInterval(0.8)
        while response == nil && !failed && Date() < deadline {
            CFRunLoopRunInMode(.defaultMode, 0.025, true)
        }
        return response
    }

    func feature(_ id: UInt16, slot: UInt8) -> UInt8? {
        guard let reply = request(slot: slot, feature: 0, function: 0,
                                  params: [UInt8(id >> 8), UInt8(id & 0xFF), 0]),
              reply[4] != 0 else { return nil }
        return reply[4]
    }

    func deviceName(feature: UInt8, slot: UInt8) -> String? {
        guard let countReply = request(slot: slot, feature: feature, function: 0) else { return nil }
        let length = Int(countReply[4])
        guard length > 0, length <= 128 else { return nil }
        var bytes: [UInt8] = []
        while bytes.count < length {
            guard let reply = request(slot: slot, feature: feature, function: 1, params: [UInt8(bytes.count)]) else { return nil }
            bytes.append(contentsOf: reply.dropFirst(4).prefix(length - bytes.count))
        }
        return String(bytes: bytes, encoding: .utf8)
    }
}

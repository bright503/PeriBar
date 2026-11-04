import Foundation
import IOKit.hid

func require(_ condition: @autoclosure () -> Bool, _ name: String) {
    guard condition() else { fatalError("Failed: \(name)") }
}

func protocolChecks() {
    var sample = [UInt8](repeating: 0, count: 32)
    sample.replaceSubrange(0..<13, with: [0xA4, 0x50, 0x42, 1, 6, 1, 67, 0xA0, 0x0F, 0, 0x34, 0x12, 4])
    require(KeychronTelemetry.decode(sample)?.millivolts == 4000, "voltage byte order")
    require(KeychronTelemetry.decode(sample)?.sequence == 0x1234, "sequence byte order")
    require(KeychronTelemetry.decode([0] + sample)?.percent == 67, "zero report ID")
    sample[9] = 1
    require(KeychronTelemetry.decode(sample)?.charge == .charging, "charging")
    sample[5] = 0
    require(KeychronTelemetry.decode(sample)?.isValid == false, "startup reading invalid")
    sample[3] = 2
    require(KeychronTelemetry.decode(sample) == nil, "unknown protocol version")
    sample[3] = 1
    sample[6] = 101
    require(KeychronTelemetry.decode(sample) == nil, "invalid percentage")
    require(KeychronTelemetry.decode([0xA4, 0x50]) == nil, "truncated report")
    sample[6] = 0
    sample[5] = 1
    require(KeychronTelemetry.decode(sample)?.percent == 0, "valid zero battery")
    sample[8] = 0
    require(KeychronTelemetry.decode(sample) == nil, "invalid voltage")
    print("Keychron protocol checks passed")
}

final class ProbeChannel {
    let device: IOHIDDevice
    var name: String { IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Keychron" }
    let diagnose = CommandLine.arguments.contains("--diagnose")
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 256)
    var reports = 0
    init(_ device: IOHIDDevice) { self.device = device }
    deinit { buffer.deallocate() }
    func open() -> Bool {
        let code = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard code == kIOReturnSuccess else {
            print("  Cannot open vendor interface:", code)
            return false
        }
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 256, { context, result, _, _, _, data, count in
            guard result == kIOReturnSuccess, let context else { return }
            let channel = Unmanaged<ProbeChannel>.fromOpaque(context).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: data, count: count))
            if channel.diagnose {
                print("RX [\(channel.name)]", bytes.map { String(format: "%02X", $0) }.joined(separator: " "))
                fflush(stdout)
            }
            if bytes.count == 32 && bytes[0] == 0xAB && bytes[1] == 5 {
                let modes = [1: "USB", 2: "Bluetooth", 4: "2.4G"]
                print("Keyboard active mode:", modes[Int(bytes[2])] ?? "unknown", "USB power sense:", bytes[3])
                fflush(stdout)
            }
            guard let value = KeychronTelemetry.decode(bytes) else { return }
            channel.reports += 1
            if value.isValid {
                print("Q6 Max: \(value.percent)% / \(value.millivolts) mV / \(value.charge.title) / sequence \(value.sequence)")
            } else {
                print("Q6 Max telemetry received; battery measurement warming up / sequence \(value.sequence)")
            }
            fflush(stdout)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        if diagnose {
            var query = [UInt8](repeating: 0, count: 32)
            query[0] = 0xA1 // Read-only Keychron firmware version query.
            let result = query.withUnsafeBufferPointer {
                IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, $0.baseAddress!, $0.count)
            }
            print("Firmware query [\(name)] result:", result)
            let pid = (IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? NSNumber)?.intValue
            if pid == 0x0860 {
                // Read-only factory command GET_TRANSPORT; no factory mode is enabled.
                var modeQuery = [UInt8](repeating: 0, count: 32)
                modeQuery[0] = 0xAB
                modeQuery[1] = 0x05
                modeQuery[30] = 0x05
                let modeResult = modeQuery.withUnsafeBufferPointer {
                    IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, $0.baseAddress!, $0.count)
                }
                print("Connection mode query result:", modeResult)
            }
        }
        return true
    }
    func close() {
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 256, nil, nil)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }
}

protocolChecks()
if CommandLine.arguments.contains("--self-test") { exit(0) }
let duration = CommandLine.arguments.dropFirst().compactMap(Double.init).first ?? 20
let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x3434] as CFDictionary)
var channels: [IOHIDDevice: ProbeChannel] = [:]
var attempted = Set<IOHIDDevice>()
var total = 0
let deadline = Date().addingTimeInterval(min(max(duration, 1), 60))
print("Listening for Q6 Max vendor reports for \(Int(min(max(duration, 1), 60))) seconds. No keystrokes are read.")
while Date() < deadline {
    let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
    for device in Array(channels.keys) where !devices.contains(device) {
        if let channel = channels.removeValue(forKey: device) { total += channel.reports; channel.close() }
        attempted.remove(device)
    }
    for device in devices where !attempted.contains(device) {
        let page = (IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? NSNumber)?.intValue ?? 0
        guard page >= 0xFF00 else { continue }
        attempted.insert(device)
        let pid = (IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? NSNumber)?.intValue ?? 0
        let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Keychron"
        print(String(format: "Vendor interface: %@ PID=%04X usagePage=%04X", name, pid, page))
        let channel = ProbeChannel(device)
        if channel.open() { channels[device] = channel }
    }
    fflush(stdout)
    CFRunLoopRunInMode(.defaultMode, 0.25, false)
}
for channel in channels.values { total += channel.reports; channel.close() }
print("Received \(total) PeriBar telemetry report(s).")
if total == 0 { print("No matching telemetry received; verify firmware, active mode, and receiver forwarding.") }

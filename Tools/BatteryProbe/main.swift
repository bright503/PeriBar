import Foundation

func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    guard condition() else { fatalError("Failed: \(name)") }
}
check(HIDPPBattery.decode([0x11, 1, 6, 0x12, 82, 0, 0])?.percent == 82, "battery percent")
check(HIDPPBattery.decode([0x11, 1, 6, 0x12, 0, 0, 0])?.percent == 0, "empty battery")
check(HIDPPBattery.decode([0x11, 1, 6, 0x12, 55, 0, 2])?.charge == .charging, "charging")
check(HIDPPBattery.decode([0x11, 1, 6, 0x12, 100, 0, 3])?.charge == .full, "full")
check(HIDPPBattery.decode([0x11, 1, 6, 0x12, 101, 0, 0]) == nil, "invalid percent")
check(HIDPPBattery.decode([0x11, 1]) == nil, "short packet")
print("Battery packet checks passed")
switch LogitechBatteryReader.poll() {
case .reading(let value): print("G502 X: \(value.percent)% / \(value.charge.title)")
case .unavailable(let reason): print("Device status: \(reason)")
}

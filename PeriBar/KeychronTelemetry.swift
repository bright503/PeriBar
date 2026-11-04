import Foundation

// Paired with Firmware/.../yg503_peribar/peribar_battery.h.
// Deliberately separate from HID++: Keychron does not use Logitech's protocol.
struct KeychronTelemetry {
    let percent: Int
    let millivolts: Int
    let charge: ChargeState
    let sequence: UInt16
    let isValid: Bool

    static func decode(_ input: [UInt8]) -> KeychronTelemetry? {
        var bytes = input
        // Some HID APIs include the unnumbered report's zero ID in the buffer.
        if bytes.count == 33 && bytes.first == 0 { bytes.removeFirst() }
        guard bytes.count == 32,
              Array(bytes.prefix(5)) == [0xA4, 0x50, 0x42, 1, 6],
              bytes[5] & 0xFE == 0, bytes[6] <= 100,
              bytes[9] <= 3, bytes[12] == 4 else { return nil }
        let mv = Int(bytes[7]) | Int(bytes[8]) << 8
        let valid = bytes[5] & 1 != 0
        guard !valid || (2500...5000).contains(mv) else { return nil }
        let states: [ChargeState] = [.discharging, .charging, .full, .unknown]
        return KeychronTelemetry(percent: Int(bytes[6]), millivolts: mv,
                                 charge: states[Int(bytes[9])],
                                 sequence: UInt16(bytes[10]) | UInt16(bytes[11]) << 8,
                                 isValid: valid)
    }
}

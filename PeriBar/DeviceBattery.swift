import Foundation

struct BatteryReading: Codable {
    let percent: Int
    let charge: ChargeState
    let date: Date

    var isLowBattery: Bool {
        percent <= 20 && charge != .charging
    }
}

enum ChargeState: String, Codable {
    case discharging, charging, full, unknown
    var title: String {
        switch self {
        case .discharging: return "使用电池"
        case .charging: return "正在充电"
        case .full: return "已充满"
        case .unknown: return "充电状态未知"
        }
    }
}

struct BatteryReadingCache {
    enum Device: String {
        case mouse, keyboard
    }

    var defaults: UserDefaults = .standard

    func load(_ device: Device) -> BatteryReading? {
        guard let data = defaults.data(forKey: key(device)),
              let reading = try? JSONDecoder().decode(BatteryReading.self, from: data),
              (0...100).contains(reading.percent) else { return nil }
        return reading
    }

    func save(_ reading: BatteryReading, for device: Device) {
        guard let data = try? JSONEncoder().encode(reading) else { return }
        defaults.set(data, forKey: key(device))
    }

    private func key(_ device: Device) -> String {
        "batteryReading.v1.\(device.rawValue)"
    }
}

enum PollResult {
    case reading(BatteryReading)
    case unavailable(String)
}

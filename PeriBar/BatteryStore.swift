import AppKit
import Combine
import Foundation

@MainActor
final class BatteryStore: ObservableObject {
    @Published private(set) var reading: BatteryReading?
    @Published private(set) var status = "正在查找接收器…"
    @Published private(set) var isRefreshing = false
    @Published private(set) var isCurrent = false
    @Published private(set) var keyboardReading: BatteryReading?
    @Published private(set) var keyboardStatus = "正在查找 2.4G 接收器…"
    @Published private(set) var keyboardIsCurrent = false
    private var keyboardMonitor: KeychronBatteryMonitor?
    private let cache = BatteryReadingCache()
    private let queue = DispatchQueue(label: "com.yg503.PeriBar.hid", qos: .utility)
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    var percentageText: String { reading.map { "\($0.percent)%" } ?? "—" }
    var keyboardPercentageText: String { keyboardReading.map { "\($0.percent)%" } ?? "—" }
    var mouseMenuValue: String { menuValue(reading, current: isCurrent) }
    var keyboardMenuValue: String { menuValue(keyboardReading, current: keyboardIsCurrent) }

    var menuBarSymbol: String {
        let readings = [reading, keyboardReading].compactMap { $0 }
        if readings.contains(where: { $0.percent <= 20 && $0.charge != .charging }) {
            return "battery.0percent"
        }
        if readings.contains(where: { $0.charge == .charging }) {
            return "battery.100percent.bolt"
        }
        return "battery.100percent"
    }

    var menuBarAccessibilityLabel: String {
        switch menuBarSymbol {
        case "battery.0percent": return "PeriBar 外设电量低"
        case "battery.100percent.bolt": return "PeriBar 外设充电中"
        default: return "PeriBar 外设电量"
        }
    }

    private func menuValue(_ value: BatteryReading?, current: Bool) -> String {
        guard let value else { return "—" }
        let bolt = current && value.charge == .charging ? "⚡︎" : ""
        return "\(bolt)\(value.percent)%\(current ? "" : " ·")"
    }

    init() {
        reading = cache.load(.mouse)
        keyboardReading = cache.load(.keyboard)
        if reading != nil { status = "正在查询电量 · 上次读数" }
        if keyboardReading != nil { keyboardStatus = "等待键盘上报 · 上次读数" }
        keyboardMonitor = KeychronBatteryMonitor { [weak self] event in
            guard let self else { return }
            switch event {
            case .reading(let reading):
                self.keyboardReading = reading
                self.cache.save(reading, for: .keyboard)
                self.keyboardIsCurrent = true
                self.keyboardStatus = reading.charge.title
            case .warmingUp:
                self.keyboardIsCurrent = false
                self.keyboardStatus = self.keyboardReading == nil ? "正在采样电量…" : "正在采样电量 · 上次读数"
            case .unavailable(let reason):
                self.keyboardIsCurrent = false
                self.keyboardStatus = self.keyboardReading == nil ? reason : "\(reason) · 上次读数"
            }
        }
        keyboardMonitor?.start()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refresh() }
        }
        refresh()
    }

    func refresh() {
        keyboardMonitor?.rescan()
        guard !isRefreshing else { return }
        isRefreshing = true
        queue.async { [weak self] in
            let result = LogitechBatteryReader.poll()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isRefreshing = false
                switch result {
                case .reading(let value):
                    self.reading = value
                    self.cache.save(value, for: .mouse)
                    self.isCurrent = true
                    self.status = value.charge.title
                case .unavailable(let reason):
                    self.isCurrent = false
                    self.status = self.reading == nil ? reason : "\(reason) · 上次读数"
                }
            }
        }
    }
}

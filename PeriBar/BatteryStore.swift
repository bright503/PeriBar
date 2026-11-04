import AppKit
import Combine
import Foundation

struct BatteryReading {
    let percent: Int
    let charge: ChargeState
    let date: Date
}

enum ChargeState {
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

enum PollResult {
    case reading(BatteryReading)
    case unavailable(String)
}

@MainActor
final class BatteryStore: ObservableObject {
    @Published private(set) var reading: BatteryReading?
    @Published private(set) var status = "正在查找接收器…"
    @Published private(set) var isRefreshing = false
    @Published private(set) var isCurrent = false
    private let queue = DispatchQueue(label: "com.yg503.PeriBar.hid", qos: .utility)
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    var percentageText: String { reading.map { "\($0.percent)%" } ?? "—" }
    var menuTitle: String {
        guard let reading else { return "—" }
        let bolt = isCurrent && reading.charge == .charging ? "⚡︎" : ""
        return "\(bolt)\(reading.percent)%\(isCurrent ? "" : " ·")"
    }

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    func refresh() {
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

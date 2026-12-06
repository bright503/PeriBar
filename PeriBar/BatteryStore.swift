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
    let notifier = BatteryNotifier()
    private var keyboardMonitor: KeychronBatteryMonitor?
    private let cache = BatteryReadingCache()
    private let queue = DispatchQueue(label: "com.yg503.PeriBar.hid", qos: .utility)
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    var percentageText: String { reading.map { "\($0.percent)%" } ?? "—" }
    var keyboardPercentageText: String { keyboardReading.map { "\($0.percent)%" } ?? "—" }

    var mouseMenuBarLabel: String {
        if let reading {
            return "G502 X · \(reading.percent)% · \(status)"
        }
        return "G502 X · \(status)"
    }

    var keyboardMenuBarLabel: String {
        if let keyboardReading {
            return "Q6 Max · \(keyboardReading.percent)% · \(keyboardStatus)"
        }
        return "Q6 Max · \(keyboardStatus)"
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
                self.notifier.handleLiveReading(reading, for: .keyboard)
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
                    self.notifier.handleLiveReading(value, for: .mouse)
                case .unavailable(let reason):
                    self.isCurrent = false
                    self.status = self.reading == nil ? reason : "\(reason) · 上次读数"
                }
            }
        }
    }
}

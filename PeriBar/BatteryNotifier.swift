import Combine
import Foundation
@preconcurrency import UserNotifications

struct BatteryNotificationTracker {
    enum Device: Hashable {
        case mouse
        case keyboard

        var id: String {
            switch self {
            case .mouse: return "mouse"
            case .keyboard: return "keyboard"
            }
        }

        var displayName: String {
            switch self {
            case .mouse: return "G502 X"
            case .keyboard: return "Q6 Max"
            }
        }
    }

    enum Event: Equatable {
        case lowBattery(Device, Int)
        case fullyCharged(Device)
    }

    private struct State {
        var lowBatteryNotified = false
        var sawCharging = false
        var fullNotified = false
    }

    private var states: [Device: State] = [:]

    mutating func recordLiveReading(_ reading: BatteryReading, for device: Device) -> Event? {
        var state = states[device, default: State()]
        var event: Event?

        switch reading.charge {
        case .charging:
            state.sawCharging = true
            state.fullNotified = false
            state.lowBatteryNotified = false
        case .full:
            state.lowBatteryNotified = false
            if state.sawCharging && !state.fullNotified {
                state.fullNotified = true
                state.sawCharging = false
                event = .fullyCharged(device)
            }
        case .discharging, .unknown:
            state.sawCharging = false
            state.fullNotified = false
            if reading.percent <= 20 {
                if !state.lowBatteryNotified {
                    state.lowBatteryNotified = true
                    event = .lowBattery(device, reading.percent)
                }
            } else if reading.percent >= 25 {
                state.lowBatteryNotified = false
            }
        }

        states[device] = state
        return event
    }
}

@MainActor
final class BatteryNotifier: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    private static let enabledKey = "notificationsEnabled.v1"

    @Published var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled {
                requestAuthorizationIfNeeded()
            } else {
                permissionDenied = false
            }
        }
    }
    @Published private(set) var permissionDenied = false

    private let defaults: UserDefaults
    private var tracker = BatteryNotificationTracker()

    private var notificationCenter: UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? UNUserNotificationCenter.current() : nil
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Self.enabledKey) == nil {
            self.isEnabled = true
        } else {
            self.isEnabled = defaults.bool(forKey: Self.enabledKey)
        }
        super.init()
        notificationCenter?.delegate = self
        if isEnabled {
            requestAuthorizationIfNeeded()
        }
    }

    func refreshPermissionStatus() {
        guard let center = notificationCenter else { return }
        center.getNotificationSettings { [weak self] settings in
            let denied = settings.authorizationStatus == .denied
            Task { @MainActor [weak self] in
                self?.permissionDenied = denied
            }
        }
    }

    func handleLiveReading(_ reading: BatteryReading, for device: BatteryNotificationTracker.Device) {
        let event = tracker.recordLiveReading(reading, for: device)
        guard isEnabled, let event, let center = notificationCenter else { return }

        let content = UNMutableNotificationContent()
        let identifier: String
        switch event {
        case .lowBattery(let device, let percent):
            identifier = "peribar.\(device.id).low"
            content.title = "\(device.displayName) 电量低"
            content.body = "当前剩余电量 \(percent)%，请及时充电。"
        case .fullyCharged(let device):
            identifier = "peribar.\(device.id).full"
            content.title = "\(device.displayName) 已充满"
            content.body = "电池已充满，可以拔掉充电线了。"
        }
        content.sound = .default

        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        center.add(request)
    }

    private func requestAuthorizationIfNeeded() {
        guard let center = notificationCenter else { return }
        center.getNotificationSettings { [weak self] settings in
            switch settings.authorizationStatus {
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    Task { @MainActor [weak self] in
                        self?.permissionDenied = !granted
                    }
                }
            case .denied:
                Task { @MainActor [weak self] in
                    self?.permissionDenied = true
                }
            default:
                Task { @MainActor [weak self] in
                    self?.permissionDenied = false
                }
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

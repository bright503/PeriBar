import SwiftUI
import AppKit

struct ContentView: View {
    @ObservedObject var store: BatteryStore
    @ObservedObject private var notifier: BatteryNotifier
    @StateObject private var launchAtLogin = LaunchAtLoginController()

    init(store: BatteryStore) {
        self.store = store
        _notifier = ObservedObject(wrappedValue: store.notifier)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("PeriBar").font(.headline)
                    Text("外设电量，一眼可见").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if store.isRefreshing { ProgressView().controlSize(.small) }
            }
            Divider()
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "computermouse.fill").font(.title2).frame(width: 30)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("G502 X").fontWeight(.medium)
                        Spacer()
                        Text(store.percentageText).monospacedDigit().fontWeight(.semibold)
                    }
                    Text(store.status).font(.caption).foregroundStyle(.secondary)
                    if let reading = store.reading {
                        BatteryProgressBar(
                            percent: reading.percent,
                            color: tintColor(for: reading, isCurrent: store.isCurrent)
                        )
                        Text("上次刷新：\(reading.date.formatted(date: .abbreviated, time: .standard))")
                            .font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            }
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "keyboard.fill").font(.title2).frame(width: 30)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Q6 Max").fontWeight(.medium)
                        Spacer()
                        Text(store.keyboardPercentageText).monospacedDigit().fontWeight(.semibold)
                    }
                    Text(store.keyboardStatus).font(.caption).foregroundStyle(.secondary)
                    if let reading = store.keyboardReading {
                        BatteryProgressBar(
                            percent: reading.percent,
                            color: tintColor(for: reading, isCurrent: store.keyboardIsCurrent)
                        )
                        Text("上次刷新：\(reading.date.formatted(date: .abbreviated, time: .standard))")
                            .font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 14) {
                    Toggle("登录时启动", isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.setEnabled($0) }
                    ))
                    Toggle("电量提醒", isOn: $notifier.isEnabled)
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)

                if let note = preferenceNote {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Button { store.refresh() } label: {
                    Label("刷新电量", systemImage: "arrow.clockwise")
                }.disabled(store.isRefreshing)
                Spacer()
                Button("退出") { NSApplication.shared.terminate(nil) }
            }.controlSize(.small)
            Text("鼠标每分钟刷新 · 键盘自动上报")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(20)
        .frame(width: 340)
        .onAppear {
            launchAtLogin.refreshStatus()
            notifier.refreshPermissionStatus()
        }
    }

    private func tintColor(for reading: BatteryReading, isCurrent: Bool) -> Color {
        let isLiveCharging = isCurrent && reading.charge == .charging
        return (reading.percent <= 20 && !isLiveCharging) ? .red : .green
    }

    private var preferenceNote: String? {
        if let loginNote = launchAtLogin.statusNote {
            return loginNote
        }
        if notifier.isEnabled && notifier.permissionDenied {
            return "请在系统设置 → 通知中允许 PeriBar"
        }
        return nil
    }
}

private struct BatteryProgressBar: View {
    let percent: Int
    let color: Color

    private var fraction: Double {
        min(max(Double(percent) / 100.0, 0), 1)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.1))
                Capsule()
                    .fill(color)
                    .frame(width: proxy.size.width * fraction)
            }
        }
        .frame(height: 6)
        .clipShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("电量")
        .accessibilityValue("\(percent)%")
    }
}

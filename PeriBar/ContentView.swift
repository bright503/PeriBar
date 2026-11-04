import SwiftUI
import AppKit

struct ContentView: View {
    @ObservedObject var store: BatteryStore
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
                        ProgressView(value: Double(reading.percent), total: 100)
                            .tint(reading.percent <= 20 ? .orange : .green)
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
                        ProgressView(value: Double(reading.percent), total: 100)
                            .tint(reading.percent <= 20 ? .orange : .green)
                        Text("上次刷新：\(reading.date.formatted(date: .abbreviated, time: .standard))")
                            .font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            }
            Divider()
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
    }
}

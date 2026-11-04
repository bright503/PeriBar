import SwiftUI

@main
struct PeriBarApp: App {
    @StateObject private var batteries = BatteryStore()
    var body: some Scene {
        MenuBarExtra {
            ContentView(store: batteries)
        } label: {
            Image(systemName: "battery.100percent")
                .accessibilityLabel("PeriBar 外设电量")
        }
        .menuBarExtraStyle(.window)
    }
}

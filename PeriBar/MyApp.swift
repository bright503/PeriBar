import SwiftUI

@main
struct PeriBarApp: App {
    @StateObject private var batteries = BatteryStore()
    var body: some Scene {
        MenuBarExtra {
            ContentView(store: batteries)
        } label: {
            Label(batteries.menuTitle, systemImage: "computermouse")
        }
        .menuBarExtraStyle(.window)
    }
}

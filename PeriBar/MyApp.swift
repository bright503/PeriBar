import AppKit
import Combine
import SwiftUI

@main
struct PeriBarApp: App {
    @NSApplicationDelegateAdaptor(StatusBarController.self) private var delegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class StatusBarController: NSObject, NSApplicationDelegate {
    private let batteries = BatteryStore()
    private var statusItem: NSStatusItem?
    private var lastKey: StatusBarIcon.CombinedRenderKey?
    private var lastLabel: String?
    private let popover = NSPopover()
    private var observation: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = makeStatusItem(autosaveName: "PeriBar.status")
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: ContentView(store: batteries))
        updateIcons()
        // Published properties notify before the new value is stored.
        observation = batteries.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateIcons() }
    }

    private func makeStatusItem(autosaveName: String) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: StatusBarIcon.combinedStatusItemLength)
        item.autosaveName = autosaveName
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePanel(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        return item
    }

    private func updateIcons() {
        guard let button = statusItem?.button else { return }
        let key = StatusBarIcon.CombinedRenderKey(
            keyboard: StatusBarIcon.RenderKey(
                device: .keyboard,
                reading: batteries.keyboardReading,
                isCurrent: batteries.keyboardIsCurrent
            ),
            mouse: StatusBarIcon.RenderKey(
                device: .mouse,
                reading: batteries.reading,
                isCurrent: batteries.isCurrent
            )
        )
        if key != lastKey {
            button.image = StatusBarIcon.renderCombined(for: key)
            lastKey = key
        }
        let label = "\(batteries.keyboardMenuBarLabel)\n\(batteries.mouseMenuBarLabel)"
        if label != lastLabel {
            button.toolTip = label
            button.setAccessibilityLabel(label)
            lastLabel = label
        }
    }

    @objc private func togglePanel(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
}

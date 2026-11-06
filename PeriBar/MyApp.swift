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
    private let popover = NSPopover()
    private var observation: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        if let button = item.button {
            button.target = self
            button.action = #selector(showPanel)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: ContentView(store: batteries))
        updateIcon()
        // Published properties notify before the new value is stored.
        observation = batteries.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateIcon() }
    }

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        let image = NSImage(systemSymbolName: batteries.menuBarSymbol,
                            accessibilityDescription: batteries.menuBarAccessibilityLabel)
        image?.isTemplate = true
        button.image = image
        button.setAccessibilityLabel(batteries.menuBarAccessibilityLabel)
    }

    @objc private func showPanel() {
        guard let button = statusItem?.button else { return }
        if !popover.isShown {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        popover.contentViewController?.view.window?.makeKey()
    }
}

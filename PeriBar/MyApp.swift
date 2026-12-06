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
    private var mouseItem: NSStatusItem?
    private var keyboardItem: NSStatusItem?
    private weak var popoverAnchorButton: NSStatusBarButton?
    private var lastKeyboardKey: StatusBarIcon.RenderKey?
    private var lastMouseKey: StatusBarIcon.RenderKey?
    private var lastKeyboardLabel: String?
    private var lastMouseLabel: String?
    private let popover = NSPopover()
    private var observation: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Status items are inserted right-to-left, so create mouse first for [Keyboard] [Mouse].
        mouseItem = makeStatusItem(autosaveName: "PeriBar.mouse")
        keyboardItem = makeStatusItem(autosaveName: "PeriBar.keyboard")
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: ContentView(store: batteries))
        updateIcons()
        // Published properties notify before the new value is stored.
        observation = batteries.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateIcons() }
    }

    private func makeStatusItem(autosaveName: String) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = autosaveName
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePanel(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        return item
    }

    private func updateIcons() {
        updateButton(
            keyboardItem?.button,
            device: .keyboard,
            reading: batteries.keyboardReading,
            isCurrent: batteries.keyboardIsCurrent,
            label: batteries.keyboardMenuBarLabel,
            lastKey: &lastKeyboardKey,
            lastLabel: &lastKeyboardLabel
        )
        updateButton(
            mouseItem?.button,
            device: .mouse,
            reading: batteries.reading,
            isCurrent: batteries.isCurrent,
            label: batteries.mouseMenuBarLabel,
            lastKey: &lastMouseKey,
            lastLabel: &lastMouseLabel
        )
    }

    private func updateButton(
        _ button: NSStatusBarButton?,
        device: StatusBarIcon.Device,
        reading: BatteryReading?,
        isCurrent: Bool,
        label: String,
        lastKey: inout StatusBarIcon.RenderKey?,
        lastLabel: inout String?
    ) {
        guard let button else { return }
        let key = StatusBarIcon.RenderKey(device: device, reading: reading, isCurrent: isCurrent)
        if key != lastKey {
            button.image = StatusBarIcon.render(for: key)
            lastKey = key
        }
        if label != lastLabel {
            button.toolTip = label
            button.setAccessibilityLabel(label)
            lastLabel = label
        }
    }

    @objc private func togglePanel(_ sender: NSStatusBarButton) {
        if popover.isShown && popoverAnchorButton === sender {
            popover.performClose(sender)
            popoverAnchorButton = nil
            return
        }
        if popover.isShown {
            popover.performClose(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        popoverAnchorButton = sender
        popover.contentViewController?.view.window?.makeKey()
    }
}

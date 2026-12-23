import AppKit

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let bridge = Bridge()
    private var item: NSStatusItem?
    private let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let pause = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "Drawbridge")
        let menu = NSMenu()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        menu.addItem(withTitle: "Drawbridge \(version)", action: nil, keyEquivalent: "")
        menu.addItem(status)
        menu.addItem(withTitle: "From the keyboard: ⌥⌘↓", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.delegate = self
        pause.target = self
        menu.addItem(pause)
        menu.addItem(withTitle: "Quit Drawbridge", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        self.item = item
        bridge.start()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        bridge.endCall()  // the menu needs the arrows itself
        status.title = bridge.status
    }

    @objc private func togglePause() {
        bridge.isPaused.toggle()
        pause.state = bridge.isPaused ? .on : .off
        item?.button?.appearsDisabled = bridge.isPaused
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

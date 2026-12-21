import AppKit
import ApplicationServices
import ServiceManagement

@main
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static func main() {
        let application = NSApplication.shared
        let delegate = App()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }

    private let pad = Trackpad()
    private let keyboard = Keyboard()
    private let controller = Controller()
    private var mode = OutputMode(preference: UserDefaults.standard.string(forKey: "outputMode"))
    private var enabled = false

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let power = NSSwitch()
    private let status = NSTextField(labelWithString: "")
    private var outputs = [OutputMode: NSMenuItem]()
    private let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let access = NSMenuItem(title: "Allow Accessibility Access…", action: #selector(requestAccess), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        pad.onMove = { [weak self] offset in self?.move(offset) }
        pad.onReset = { [weak self] in self?.neutral() }
        pad.onFailure = { [weak self] message in self?.failed(message) }
        controller.onFailure = pad.onFailure

        menu.delegate = self
        menu.autoenablesItems = false
        menu.addItem(header())
        if #available(macOS 27, *) { access.title = "Allow Device Control…" }
        access.target = self
        menu.addItem(access)
        menu.addItem(.separator())
        if #available(macOS 14, *) {
            menu.addItem(.sectionHeader(title: "Output"))
        }
        for output in OutputMode.allCases {
            let choice = NSMenuItem(title: output.label, action: #selector(chooseOutput), keyEquivalent: "")
            choice.target = self
            let symbol = output == .controller ? "gamecontroller" : "arrowkeys"
            choice.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                ?? NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
            choice.toolTip = output == .controller ? "Analog left stick via OpenJoystickDriver" : "Eight directions with key repeat"
            if output == .controller && !Controller.available {
                if #available(macOS 14.4, *) { choice.subtitle = "Requires OpenJoystickDriver" }
            }
            menu.addItem(choice)
            outputs[output] = choice
        }
        menu.addItem(.separator())
        login.target = self
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit TrackpadThumbstick", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        item.button?.setAccessibilityLabel("TrackpadThumbstick")
        refresh()

        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(suspend), name: name, object: nil)
        }
    }

    private func header() -> NSMenuItem {
        let row = NSMenuItem()
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 254, height: 56))
        let title = NSTextField(labelWithString: "TrackpadThumbstick")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        title.frame = NSRect(x: 14, y: 28, width: 180, height: 18)
        status.font = .systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor
        status.frame = NSRect(x: 14, y: 10, width: 180, height: 16)
        power.setAccessibilityLabel("Enable thumbstick")
        power.target = self
        power.action = #selector(toggle)
        power.sizeToFit()
        power.setFrameOrigin(NSPoint(x: view.frame.width - power.frame.width - 14,
                                     y: (view.frame.height - power.frame.height) / 2))
        power.autoresizingMask = .minXMargin
        for control in [title, status, power] { view.addSubview(control) }
        row.view = view
        return row
    }

    func menuWillOpen(_ menu: NSMenu) {
        neutral()
        refresh()
    }

    private func refresh() {
        item.button?.image = joystickIcon(enabled: enabled)
        item.button?.toolTip = "TrackpadThumbstick · " + (enabled ? mode.label : "Off")
        power.state = enabled ? .on : .off
        status.stringValue = enabled ? "On in all apps" : "Off"
        for (value, choice) in outputs { choice.state = value == mode ? .on : .off }
        access.isHidden = AXIsProcessTrusted()
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggle() {
        menu.cancelTracking()
        if enabled { disable() } else { enable() }
    }

    @objc private func chooseOutput(_ sender: NSMenuItem) {
        guard let selected = outputs.first(where: { $0.value === sender })?.key, selected != mode else { return }
        let wasEnabled = enabled
        disable()
        mode = selected
        UserDefaults.standard.set(mode.rawValue, forKey: "outputMode")
        if wasEnabled { enable() } else { refresh() }
    }

    private func enable() {
        guard AXIsProcessTrusted() else {
            refresh()
            requestAccess()
            return
        }
        do {
            if mode == .controller { try controller.start() }
            try pad.start()
            enabled = true
            refresh()
        } catch {
            failed(error.localizedDescription)
        }
    }

    private func move(_ offset: CGPoint) {
        guard enabled else { return }
        switch mode {
        case .arrows:
            keyboard.set(Stick.arrows(offset))
        case .controller:
            let position = Stick.vector(offset)
            controller.send(x: position.x, y: position.y)
        }
    }

    private func neutral() {
        keyboard.set([])
        controller.send(x: 0, y: 0)
    }

    private func disable() {
        enabled = false
        pad.stop()
        neutral()
        controller.stop()
        refresh()
    }

    @objc private func suspend(_ notification: Notification) { disable() }
    func applicationWillTerminate(_ notification: Notification) { disable() }

    @objc private func requestAccess() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch {
            show("Could not change Launch at Login", error.localizedDescription)
        }
        refresh()
    }

    private func failed(_ message: String) {
        disable()
        show("Thumbstick turned off", message)
    }

    private func show(_ title: String, _ detail: String) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = detail
            alert.runModal()
        }
    }
}

import AppKit
import ServiceManagement
import OSLog

@main
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static func main() {
        if CommandLine.arguments.contains(PointerGuard.argument) { PointerGuard.watch() }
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
    private let power = NSMenuItem(title: "Enable Thumbstick", action: #selector(toggle), keyEquivalent: "")
    private var retry: Timer?
    private let log = Logger(subsystem: "com.m4r5w0n6.TrackpadThumbstick", category: "Input")
    private var authorized: Bool {
        // Only Arrow Keys needs permission to send events to other apps.
        (mode == .controller && CGPreflightListenEventAccess()) || CGPreflightPostEventAccess()
    }

    private var paneName: String {
        if mode == .controller { return "Input Monitoring" }
        if #available(macOS 27.3, *) { return "System & App Protection Override" }
        if #available(macOS 27, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }
    private var outputs = [OutputMode: NSMenuItem]()
    private let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let access = NSMenuItem(title: "Open Permission Settings…", action: #selector(requestAccess), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        pad.onMove = { [weak self] offset in self?.move(offset) }
        pad.onReset = { [weak self] in self?.neutral() }
        pad.onFailure = { [weak self] message in self?.failed(message) }
        controller.onFailure = pad.onFailure

        menu.delegate = self
        menu.autoenablesItems = false
        if #available(macOS 14, *) {
            menu.addItem(.sectionHeader(title: "TrackpadThumbstick"))
        }
        power.target = self
        menu.addItem(power)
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
        if CommandLine.arguments.contains("--enable") {
            DispatchQueue.main.async { self.enable() }
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        neutral()
        refresh()
    }

    private func refresh() {
        item.button?.image = joystickIcon(enabled: enabled)
        let waiting = retry != nil
        access.toolTip = "Privacy & Security → " + paneName
        let detail = waiting ? "Waiting for permission" : (enabled ? "On in all apps" : "Off")
        item.button?.toolTip = "TrackpadThumbstick · " + detail
        power.title = waiting ? "Cancel Activation" : "Enable Thumbstick"
        power.state = waiting ? .mixed : (enabled ? .on : .off)
        if #available(macOS 14.4, *) {
            power.subtitle = (!authorized && !waiting) ? (mode == .controller ? "Needs Input Monitoring" : "Needs permission to send arrows") : detail
            access.subtitle = paneName
        }
        for (value, choice) in outputs { choice.state = value == mode ? .on : .off }
        access.isHidden = enabled
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggle() {
        if enabled || retry != nil { disable() } else { enable() }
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
        guard !enabled else { return }
        if mode == .controller && !Controller.available {
            show("Controller unavailable", "Install OpenJoystickDriver in Applications or choose Arrow Keys.")
            return
        }
        // Per-app Accessibility trust is not a test of Quartz event access.
        guard authorized else {
            log.info("Activation waiting for event access")
            waitForAccess()
            requestAccess()
            return
        }
        cancelRetry()
        do {
            try pad.start()
            if mode == .controller { try controller.start() }
            enabled = true
            refresh()
            log.info("Global thumbstick enabled")
        } catch {
            failed(error.localizedDescription)
        }
    }

    private func waitForAccess() {
        cancelRetry()
        let deadline = Date().addingTimeInterval(120)
        retry = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if self.authorized {
                self.enable()
            } else if Date() >= deadline {
                self.cancelRetry()
                self.refresh()
                self.log.info("Event access not granted, activation cancelled")
            }
        }
        refresh()
    }

    private func cancelRetry() {
        retry?.invalidate()
        retry = nil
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
        cancelRetry()
        enabled = false
        pad.stop()
        neutral()
        controller.stop()
        refresh()
    }

    @objc private func suspend(_ notification: Notification) { disable() }
    func applicationWillTerminate(_ notification: Notification) { disable() }

    @objc private func requestAccess() {
        // Request the event permission so macOS can list the app. A previously
        // denied or dismissed prompt may never appear again. Always open Settings.
        DispatchQueue.main.async { [self] in
            if !authorized {
                if mode == .controller { _ = CGRequestListenEventAccess() }
                else { _ = CGRequestPostEventAccess() }
            }
            let pane = mode == .controller ? "Privacy_ListenEvent" : "Privacy_Accessibility"
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane)!
            if NSWorkspace.shared.open(url) {
                log.info("Opened input permission settings")
            } else {
                show("Open System Settings", "Under Privacy & Security → \(paneName), add TrackpadThumbstick from Applications, then turn it on.")
            }
        }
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
        log.error("Could not use thumbstick: \(message, privacy: .public)")
        disable()
        show("Thumbstick turned off", message)
    }

    private func show(_ title: String, _ detail: String) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = detail
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}

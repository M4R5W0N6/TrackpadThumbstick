import Foundation
import IOKit.hidsystem

/// Change only the trackpad's pointer response. Touch frames and external
/// mice use independent paths. No system preferences are written.
enum TrackpadPointer {
    typealias Record = [String: Any]
    static let key = "UserPointerAccelCurvesKey"
    // A zero curve is rejected. The smallest positive 16.16 coefficient
    // raised to the fourth power yields sub-pixel output for physical motion.
    static let muted: NSArray = [["HIDAccelIndex": 0, "HIDAccelGainQuartic": 1]]

    // The simple HID client cannot access the per-device pointer filter.
    // Resolve the full client at runtime because this API is undocumented.
    private static func makeClient() -> IOHIDEventSystemClient? {
        typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<IOHIDEventSystemClient>?
        guard let handle = dlopen(nil, RTLD_LAZY) else { return nil }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, "IOHIDEventSystemClientCreate") else { return nil }
        return unsafeBitCast(symbol, to: Create.self)(nil)?.takeRetainedValue()
    }

    static func filter(_ record: Record) -> Record? {
        guard let filters = record["ServiceFilterDebug"] as? [Record] else { return nil }
        return filters.compactMap { $0["plugin"] as? Record }.first {
            $0["Class"] as? String == "IOHIDPointerScrollFilter" &&
                $0["HIDPointerAccelerationType"] as? String == "HIDTrackpadAcceleration"
        }
    }

    static func curves(_ filter: Record) -> NSArray? {
        guard let properties = filter["Property"] as? Record else { return nil }
        guard let value = properties[key] else { return [] }
        return value as? NSArray
    }

    enum Decision { case change, skip, conflict }

    static func decision(for profile: Record, enabling: Bool) -> Decision {
        guard let previous = curves(profile) else { return enabling ? .conflict : .skip }
        if enabling { return previous.count == 0 || previous == muted ? .change : .conflict }
        return previous == muted ? .change : .skip
    }

    private static func profiles(_ client: IOHIDEventSystemClient) -> [UInt64: Record]? {
        guard let records = IOHIDEventSystemClientCopyProperty(client, "ServiceRecords" as CFString) as? [Record] else { return nil }
        var result = [UInt64: Record]()
        for record in records {
            if let id = record["IORegistryEntryID"] as? UInt64, let profile = filter(record) {
                result[id] = profile
            }
        }
        return result
    }

    static func setMuted(_ enabled: Bool) -> Bool {
        guard let client = makeClient(),
              let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] else { return false }
        guard let before = profiles(client) else { return false }
        let target: NSArray = enabled ? muted : []
        var changed = [UInt64]()
        var failed = false
        for service in services {
            // Digitizers conforming to Touch Pad only. Never modify a mouse.
            guard IOHIDServiceClientConformsTo(service, 0x0d, 0x05) != 0,
                  let id = IOHIDServiceClientGetRegistryID(service) as? UInt64,
                  let profile = before[id] else { continue }
            switch decision(for: profile, enabling: enabled) {
            case .skip: continue
            case .conflict: return false
            case .change:
                if IOHIDServiceClientSetProperty(service, key as CFString, target) {
                    changed.append(id)
                } else {
                    // Still attempt to restore every other trackpad.
                    failed = true
                }
            }
        }
        guard !failed else { return false }
        guard !changed.isEmpty else { return !enabled }
        guard let after = profiles(client) else { return false }
        return changed.allSatisfy { id in
            guard let profile = after[id], curves(profile) == target else { return false }
            guard enabled else { return true }
            guard let pointer = profile["Pointer Accelerator"] as? Record,
                  let curve = pointer["Accelerator"] as? Record else { return false }
            return ["GainLinear", "GainParabolic", "GainCubic"].allSatisfy { curve[$0] as? Int == 0 }
        }
    }
}

/// The HID setting survives process exit. A copy of this executable waits
/// on a pipe and restores normal tracking even if the menu app crashes.
final class PointerGuard {
    static let argument = "--restore-on-close"
    var onFailure: ((String) -> Void)?
    private var watcher: (child: Process, input: FileHandle, exited: DispatchSemaphore)?

    static func watch() {
        _ = FileHandle.standardInput.readDataToEndOfFile()
        exit(TrackpadPointer.setMuted(false) ? 0 : 1)
    }

    func start() throws {
        let helper = Process()
        let pipe = Pipe()
        let exited = DispatchSemaphore(value: 0)
        helper.executableURL = Bundle.main.executableURL
        helper.arguments = [Self.argument]
        helper.standardInput = pipe
        helper.terminationHandler = { [weak self] process in
            exited.signal()
            DispatchQueue.main.async {
                guard let self, self.watcher?.child === process else { return }
                self.stop()
                self.onFailure?("The trackpad restoration helper stopped unexpectedly.")
            }
        }
        try helper.run()
        watcher = (helper, pipe.fileHandleForWriting, exited)
        guard TrackpadPointer.setMuted(true), helper.isRunning else {
            stop()
            throw NSError(domain: "Trackpad", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "Could not isolate trackpad motion. Check for a connected Apple trackpad and other utilities that change its acceleration."
            ])
        }
    }

    func stop() {
        guard let watcher else { return }
        self.watcher = nil
        try? watcher.input.close()
        if watcher.exited.wait(timeout: .now() + 1) == .timedOut {
            if watcher.child.isRunning { watcher.child.terminate() }
        } else if watcher.child.terminationStatus == 0 { return }
        if !TrackpadPointer.setMuted(false) {
            onFailure?("Could not restore trackpad pointing. Restart your Mac to reset the input driver.")
        }
    }

    deinit { stop() }
}

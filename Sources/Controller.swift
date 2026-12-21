import Darwin
import Foundation

/// Main-queue adapter for OpenJoystickDriver's signed virtual gamepad.
final class Controller {
    var onFailure: ((String) -> Void)?

    private static var executable: URL? {
        let files = FileManager.default
        return files.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
            .map { $0.appendingPathComponent("OpenJoystickDriver.app/Contents/MacOS/OpenJoystickDriver") }
            .first { files.isExecutableFile(atPath: $0.path) }
    }

    static var available: Bool { executable != nil }

    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var command: URL { directory.appendingPathComponent("ojd") }
    private var process: Process?
    private var input: FileHandle?
    private var ready = false
    private static let neutral = "{\"axes\":{\"LeftStickX\":0,\"LeftStickY\":0}}\n"
    private var frame = neutral

    func start() throws {
        guard process == nil else { return }
        guard let executable = Self.executable else {
            throw NSError(domain: "Controller", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Install OpenJoystickDriver in Applications to use Controller mode."
            ])
        }

        // The app selects its CLI when launched by the name ojd.
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            try files.createSymbolicLink(at: command, withDestinationURL: executable)
            try launch(["--quiet", "service", "start"])
        } catch {
            try? files.removeItem(at: directory)
            throw error
        }
    }

    private func launch(_ arguments: [String], pipe: Pipe? = nil) throws {
        let child = Process()
        child.executableURL = command
        child.arguments = arguments
        if let pipe { child.standardInput = pipe } else { child.standardInput = FileHandle.nullDevice }
        child.standardOutput = FileHandle.nullDevice
        let starting = pipe == nil
        child.terminationHandler = { [weak self] finished in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.process === finished else { return }
                guard starting, finished.terminationStatus == 0 else {
                    self.fail("OpenJoystickDriver disconnected. Check its service and permissions.")
                    return
                }
                do { try self.openFeed() } catch { self.fail(error.localizedDescription) }
            }
        }
        try child.run()
        process = child
    }

    private func openFeed() throws {
        let pipe = Pipe()
        let handle = pipe.fileHandleForWriting
        let fd = handle.fileDescriptor
        // Never stall the event tap or signal the entire app on a broken feed.
        guard fcntl(fd, F_SETNOSIGPIPE, 1) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        try launch(["--quiet", "virtual", "feed", "--as", "game-controller-compatible"], pipe: pipe)
        // Settle at center while macOS publishes the device. Sending a held
        // deflection before the game can attach loses its first change.
        input = handle
        write(Self.neutral)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self, process] in
            guard let self, self.process === process else { return }
            self.ready = true
            self.write(self.frame)
        }
    }

    func send(x: Double, y: Double) {
        guard process != nil else { return }
        let scale = max(1, hypot(x, y))
        // OJD uses positive Y down. Keep only the latest position during startup.
        let next = x.isFinite && y.isFinite && (x != 0 || y != 0)
            ? "{\"axes\":{\"LeftStickX\":\(x / scale),\"LeftStickY\":\(-y / scale)}}\n"
            : Self.neutral
        guard frame != next else { return }
        frame = next
        if ready { write(next) }
    }

    private func write(_ frame: String) {
        guard let input else { return }
        let size = frame.utf8.count
        let sent = frame.withCString { Darwin.write(input.fileDescriptor, $0, size) }
        if sent != size, process != nil { fail("OpenJoystickDriver stopped accepting input.") }
    }

    private func fail(_ message: String) {
        stop()
        onFailure?(message)
    }

    func stop() {
        guard let child = process else { return }
        process = nil
        ready = false
        frame = Self.neutral
        write(frame)
        try? input?.close() // EOF disconnects only this virtual gamepad.
        input = nil
        try? FileManager.default.removeItem(at: directory)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if child.isRunning { child.terminate() }
        }
    }

    deinit { stop() }
}

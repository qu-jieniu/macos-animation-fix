import AppKit
import Foundation
import CoreGraphics
import CoreVideo
@preconcurrency import ScreenCaptureKit
import CoreMedia
import Darwin

private let captureWidth = 36
private let captureHeight = 64
private let stateDirectory = NSHomeDirectory() + "/.local/state/dellsmooth"
private let statePath = stateDirectory + "/state.json"
private let instancePath = stateDirectory + "/daemon.pid"

struct Status: Codable {
    var version = 2
    var pid: Int32
    var enabled: Bool
    var phase: String
    var detail: String
    var completeFrames: Int
    var failures: Int
    var displayID: UInt32?
    var captureWidth = 36
    var captureHeight = 64
    var maximumFPS = 1
    var showsCursor = true
    var capturesAudio = false
    var timingRunning: Bool
    var timingCallbacks: UInt64
    var timingDisplayID: UInt32?
}

private struct Request: Codable { let command: String }
private struct Reply: Codable {
    let ok: Bool
    let message: String
    let status: Status?
}

private enum ToolError: LocalizedError {
    case invalidCommand(String)
    case notRunning
    case connectionFailed(String)
    case invalidReply

    var errorDescription: String? {
        switch self {
        case .invalidCommand(let command): return "Invalid command: \(command)"
        case .notRunning: return "DellSmooth daemon is not running. Start it with: dellsmooth daemon"
        case .connectionFailed(let message): return "Control connection failed: \(message)"
        case .invalidReply: return "Invalid control response"
        }
    }
}

private func ensureStateDirectory() throws {
    try FileManager.default.createDirectory(atPath: stateDirectory, withIntermediateDirectories: true)
    var info = stat()
    guard lstat(stateDirectory, &info) == 0,
          info.st_mode & S_IFMT == S_IFDIR,
          info.st_uid == getuid() else { throw ToolError.connectionFailed("unsafe state directory") }
    guard chmod(stateDirectory, S_IRWXU) == 0 else { throw ToolError.connectionFailed("cannot secure state directory") }
}


@objc(DellSmoothControl)
public protocol DellSmoothControl {
    func ping(_ reply: @escaping (String) -> Void)
    func command(_ request: String, withReply reply: @escaping (String) -> Void)
}

final class ControlEndpoint: NSObject, DellSmoothControl {
    private let controller: Controller
    fileprivate init(controller: Controller) {
        self.controller = controller
        super.init()
    }
    @MainActor
    func ping(_ reply: @escaping (String) -> Void) {
        reply("pong")
    }
    @MainActor
    func command(_ request: String, withReply reply: @escaping (String) -> Void) {
        guard let data = request.data(using: .utf8),
              let request = try? JSONDecoder().decode(Request.self, from: data) else {
            reply("{\"ok\":false,\"message\":\"Invalid request\",\"status\":null}")
            return
        }
        let result = controller.handleCommand(request.command)
        if let data = try? JSONEncoder().encode(result), let text = String(data: data, encoding: .utf8) {
            reply(text)
        } else {
            reply("{\"ok\":false,\"message\":\"Response encoding failed\",\"status\":null}")
        }
    }
}

final class EndpointListener: NSObject, NSXPCListenerDelegate {
    private let endpoint: ControlEndpoint
    fileprivate init(controller: Controller) {
        endpoint = ControlEndpoint(controller: controller)
        super.init()
    }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: DellSmoothControl.self)
        connection.exportedObject = endpoint
        connection.activate()
        return true
    }
}

private func sendRequest(_ request: Request, timeout: Double = 10) throws -> Reply {
    try ensureStateDirectory()
    let connection = NSXPCConnection(machServiceName: "local.jieniu.DellSmooth.control", options: [])
    connection.remoteObjectInterface = NSXPCInterface(with: DellSmoothControl.self)
    connection.activate()
    defer { connection.invalidate() }
    let proxy = connection.remoteObjectProxyWithErrorHandler { error in
        fputs("dellsmooth XPC: \(error.localizedDescription)\n", stderr)
    } as? DellSmoothControl
    if request.command == "ping" {
        let semaphore = DispatchSemaphore(value: 0)
        var pong = false
        proxy?.ping { value in
            pong = value == "pong"
            semaphore.signal()
        }
        if semaphore.wait(timeout: .now() + timeout) == .timedOut { throw ToolError.connectionFailed("ping timed out") }
        return Reply(ok: pong, message: pong ? "pong" : "invalid pong", status: nil)
    }
    guard let proxy else { throw ToolError.connectionFailed("no control proxy") }
    let requestText = String(data: try JSONEncoder().encode(request), encoding: .utf8)!
    var result: Reply?
    let semaphore = DispatchSemaphore(value: 0)
    proxy.command(requestText) { text in
        if let data = text.data(using: .utf8) { result = try? JSONDecoder().decode(Reply.self, from: data) }
        semaphore.signal()
    }
    if semaphore.wait(timeout: .now() + timeout) == .timedOut { throw ToolError.connectionFailed("command timed out") }
    guard let result else { throw ToolError.invalidReply }
    return result
}

private func printReply(_ reply: Reply, json: Bool) {
    if json, let status = reply.status {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(status), let text = String(data: data, encoding: .utf8) { print(text) }
    } else {
        print(reply.message)
        if let status = reply.status {
            print("enabled=\(status.enabled) phase=\(status.phase) detail=\(status.detail)")
            print("completeFrames=\(status.completeFrames) failures=\(status.failures)")
            print("timingRunning=\(status.timingRunning) timingCallbacks=\(status.timingCallbacks)")
        }
    }
}

private func runClient(_ arguments: [String]) throws -> Int32 {
    guard let command = arguments.first else { throw ToolError.invalidCommand("") }
    let json = arguments.contains("--json")
    if command == "wait" {
        let deadline = Date().addingTimeInterval(10)
        var last: Reply?
        while Date() < deadline {
            let reply = try sendRequest(Request(command: "wait"))
            if reply.ok {
                printReply(reply, json: json)
                return 0
            }
            last = reply
            usleep(100000)
        }
        printReply(Reply(ok: false, message: "Capture did not become healthy within 10 seconds", status: last?.status), json: json)
        return 1
    }
    let reply = try sendRequest(Request(command: command))
    printReply(reply, json: json)
    if command == "quit" && reply.ok {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["disable", "gui/\(getuid())/local.jieniu.DellSmooth"]
        try? process.run()
        process.waitUntilExit()
    }
    return reply.ok ? 0 : 1
}

@MainActor
private final class Controller: NSObject, SCStreamDelegate, SCStreamOutput {
    private enum Phase: String { case idle, preparing, starting, running, stopping }
    private var phase: Phase = .idle
    private var capture: SCStream?
    private var enabled = true
    var quitting = false
    private var revision = 0
    private var captureRevision = 0
    private var completeFrames = 0
    private var failures = 0
    private var nextStart = Date.distantPast
    private var pending: DispatchWorkItem?
    private var pendingGeneration = 0
    private var detail = "Starting"
    private var displayID: CGDirectDisplayID?
    private var lockFD: Int32 = -1
    private var listener: NSXPCListener?
    private var listenerDelegate: EndpointListener?
    private var timingLink: CVDisplayLink?
    private var timingDisplayID: CGDirectDisplayID?
    private let timingCallbacks = CallbackCounter()

    final class CallbackCounter {
        private var count: UInt64 = 0
        private var lock = os_unfair_lock()
        func increment() { os_unfair_lock_lock(&lock); count &+= 1; os_unfair_lock_unlock(&lock) }
        var value: UInt64 { os_unfair_lock_lock(&lock); let result = count; os_unfair_lock_unlock(&lock); return result }
        func reset() { os_unfair_lock_lock(&lock); count = 0; os_unfair_lock_unlock(&lock) }
    }

    func startDaemon() throws {
        try ensureStateDirectory()
        lockFD = open(instancePath, O_RDWR | O_CREAT, S_IRUSR | S_IWUSR)
        guard lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) == 0 else {
            if lockFD >= 0 { close(lockFD) }
            throw ToolError.connectionFailed("another DellSmooth daemon is already running")
        }
        guard ftruncate(lockFD, 0) == 0 else { throw ToolError.connectionFailed("cannot reset daemon identity") }
        let pidData = (String(getpid()) + "\n").data(using: .utf8)!
        guard pidData.withUnsafeBytes({ write(lockFD, $0.baseAddress, $0.count) }) == pidData.count else {
            throw ToolError.connectionFailed("cannot write daemon identity")
        }
        let listener = NSXPCListener(machServiceName: "local.jieniu.DellSmooth.control")
        let delegate = EndpointListener(controller: self)
        listener.delegate = delegate
        listener.resume()
        self.listener = listener
        listenerDelegate = delegate
        signal(SIGTERM) { _ in exit(0) }
        signal(SIGINT) { _ in exit(0) }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(environmentChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(environmentChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        publishStatus()
        reconcile()
        print("DELLSMOOTH_DAEMON_READY pid=\(getpid()) service=local.jieniu.DellSmooth.control")
        fflush(stdout)
    }

    private var status: Status {
        Status(pid: getpid(), enabled: enabled, phase: quitting ? "quitting" : phase.rawValue,
               detail: detail, completeFrames: completeFrames, failures: failures, displayID: displayID,
               timingRunning: timingLink.map { CVDisplayLinkIsRunning($0) != false } ?? false,
               timingCallbacks: timingCallbacks.value, timingDisplayID: timingDisplayID)
    }

    private func publishStatus() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(status) else { return }
        let temporary = statePath + ".tmp"
        do {
            try data.write(to: URL(fileURLWithPath: temporary))
            guard chmod(temporary, S_IRUSR | S_IWUSR) == 0 else { throw POSIXError(.EIO) }
            let result = temporary.withCString { temporaryPath in
                statePath.withCString { rename(temporaryPath, $0) }
            }
            guard result == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        } catch {
            try? FileManager.default.removeItem(atPath: temporary)
        }
    }

    func handleCommand(_ command: String) -> Reply {
        let reply: Reply
        switch command {
        case "status":
            reply = Reply(ok: true, message: "DellSmooth status", status: status)
        case "wait":
            let healthy = phase == .running && completeFrames > 0
            reply = Reply(ok: healthy,
                          message: healthy ? "Capture active; complete frame received" : "Capture not healthy: \(detail)",
                          status: status)
        case "pause":
            enabled = false
            invalidatePending()
            revision += 1
            failures = 0
            detail = "Paused — capture off"
            reconcile()
            reply = Reply(ok: true, message: "Capture paused; software-cursor request released when capture stops", status: status)
        case "resume":
            enabled = true
            failures = 0
            nextStart = .distantPast
            invalidatePending()
            detail = "Preparing capture"
            reconcile()
            reply = Reply(ok: true, message: "Capture enabled", status: status)
        case "restart":
            enabled = true
            failures = 0
            requestRestart(delay: 0)
            reply = Reply(ok: true, message: "Capture restart requested", status: status)
        case "quit":
            quitting = true
            enabled = false
            stopTimingLink()
            revision += 1
            invalidatePending()
            detail = "Quitting"
            reconcile()
            reply = Reply(ok: true, message: "DellSmooth daemon will stop", status: status)
        case "probe-init":
            reply = Reply(ok: true, message: "App and display initialized; no timing link started", status: status)
        case "probe-create":
            do {
                try createTimingLink()
                reply = Reply(ok: true, message: "Dell timing link created but not started", status: status)
            } catch {
                reply = Reply(ok: false, message: error.localizedDescription, status: status)
            }
        case "probe-start":
            do {
                try startTimingLink()
                reply = Reply(ok: true, message: "Dell timing callbacks started; no drawing or capture added", status: status)
            } catch {
                reply = Reply(ok: false, message: error.localizedDescription, status: status)
            }
        case "probe-stop":
            stopTimingLink()
            reply = Reply(ok: true, message: "Dell timing link stopped and released", status: status)
        default:
            reply = Reply(ok: false, message: "Unknown command: \(command)", status: status)
        }
        publishStatus()
        if quitting && phase == .idle { NSApp.terminate(nil) }
        return reply
    }

    @objc private func environmentChanged() {
        guard enabled, !quitting else { return }
        failures = 0
        requestRestart(delay: 2)
    }

    private func invalidatePending() {
        pendingGeneration += 1
        pending?.cancel()
        pending = nil
        nextStart = .distantPast
    }

    private func requestRestart(delay: TimeInterval) {
        revision += 1
        nextStart = Date().addingTimeInterval(delay)
        pendingGeneration += 1
        pending?.cancel()
        pending = nil
        detail = "Restarting capture"
        publishStatus()
        reconcile()
    }

    private func reconcile() {
        switch phase {
        case .preparing, .starting, .stopping:
            return
        case .running:
            if quitting || !enabled || captureRevision != revision { stopCurrent() }
        case .idle:
            if quitting { NSApp.terminate(nil); return }
            guard enabled else { publishStatus(); return }
            let delay = nextStart.timeIntervalSinceNow
            if delay > 0 {
                pendingGeneration += 1
                let generation = pendingGeneration
                pending?.cancel()
                let work = DispatchWorkItem { [weak self] in
                    guard let self, self.pendingGeneration == generation, self.enabled, !self.quitting else { return }
                    self.pending = nil
                    self.reconcile()
                }
                pending = work
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
                return
            }
            prepareCapture()
        }
    }

    private func prepareCapture() {
        phase = .preparing
        let token = revision
        detail = "Preparing Dell capture"
        publishStatus()
        guard CGPreflightScreenCaptureAccess() else {
            phase = .idle
            enabled = false
            detail = "Screen Recording permission required for the existing DellSmooth app"
            publishStatus()
            return
        }
        let screens = NSScreen.screens.filter { $0.localizedName.localizedCaseInsensitiveContains("U3219Q") }
        guard screens.count == 1,
              let number = screens[0].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            phase = .idle
            detail = "Waiting for one Dell U3219Q — capture off"
            displayID = nil
            publishStatus()
            return
        }
        displayID = number.uint32Value
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            DispatchQueue.main.async {
                guard self.phase == .preparing else { return }
                guard token == self.revision, self.enabled, !self.quitting else {
                    self.phase = .idle
                    self.reconcile()
                    return
                }
                if let error { self.failed("Display enumeration: \(error.localizedDescription)"); return }
                guard let display = content?.displays.first(where: { $0.displayID == self.displayID }) else {
                    self.failed("Dell display unavailable")
                    return
                }
                self.startCapture(display: display, token: token)
            }
        }
    }

    private func startCapture(display: SCDisplay, token: Int) {
        let configuration = SCStreamConfiguration()
        configuration.width = captureWidth
        configuration.height = captureHeight
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        configuration.queueDepth = 3
        configuration.showsCursor = true
        configuration.capturesAudio = false
        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: configuration, delegate: self)
        do {
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
        } catch {
            failed("Frame sink: \(error.localizedDescription)")
            return
        }
        capture = stream
        captureRevision = token
        completeFrames = 0
        phase = .starting
        detail = "Starting Dell capture"
        publishStatus()
        stream.startCapture { error in
            DispatchQueue.main.async {
                guard self.capture === stream else { return }
                if let error {
                    self.capture = nil
                    self.failed("Capture start: \(error.localizedDescription)")
                    return
                }
                self.phase = .running
                self.detail = self.completeFrames > 0 ? "Active — Dell 36×64, ≤1 FPS; cursor included, frames discarded" : "Capture started — waiting for a complete frame"
                self.publishStatus()
                self.reconcile()
            }
        }
    }

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        DispatchQueue.main.async {
            guard self.completeFrames == 0, stream === self.capture, outputType == .screen, CMSampleBufferIsValid(sampleBuffer),
                  let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let rawStatus = attachments.first?[.status] as? Int,
                  SCFrameStatus(rawValue: rawStatus) == .complete,
                  CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
            self.completeFrames = 1
            self.failures = 0
            if self.phase == .running { self.detail = "Active — Dell 36×64, ≤1 FPS; cursor included, frames discarded" }
            self.publishStatus()
        }
    }

    private func stopCurrent() {
        guard let stream = capture else { phase = .idle; reconcile(); return }
        phase = .stopping
        detail = "Stopping capture"
        publishStatus()
        stream.stopCapture { error in
            DispatchQueue.main.async {
                guard self.capture === stream else { return }
                self.capture = nil
                self.phase = .idle
                if let error {
                    self.detail = "Capture stop failed: \(error.localizedDescription)"
                    self.publishStatus()
                    NSApp.terminate(nil)
                    return
                }
                self.detail = self.enabled ? "Preparing capture" : "Paused — capture off"
                self.publishStatus()
                self.reconcile()
            }
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            guard self.capture === stream, self.phase != .stopping else { return }
            self.capture = nil
            self.failed("Capture stopped: \(error.localizedDescription)")
        }
    }

    private func failed(_ message: String) {
        phase = .idle
        detail = message
        failures += 1
        if quitting { NSApp.terminate(nil); return }
        if enabled && failures <= 3 {
            nextStart = Date().addingTimeInterval(2)
            publishStatus()
            reconcile()
        } else {
            enabled = false
            publishStatus()
        }
    }

    private func createTimingLink() throws {
        guard timingLink == nil else { return }
        let discoveredID = NSScreen.screens.first(where: { $0.localizedName.localizedCaseInsensitiveContains("U3219Q") })?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        guard let id = displayID ?? discoveredID?.uint32Value else {
            throw ToolError.connectionFailed("Dell U3219Q not found")
        }
        var link: CVDisplayLink?
        let result = CVDisplayLinkCreateWithCGDisplay(id, &link)
        guard result == kCVReturnSuccess, let link, CVDisplayLinkGetCurrentCGDisplay(link) == id else {
            throw ToolError.connectionFailed("Dell display-link creation failed: \(result)")
        }
        timingDisplayID = id
        timingCallbacks.reset()
        timingLink = link
        publishStatus()
    }

    private func startTimingLink() throws {
        try createTimingLink()
        guard let link = timingLink else { throw ToolError.connectionFailed("no Dell timing link") }
        guard !CVDisplayLinkIsRunning(link) else { return }
        let result = CVDisplayLinkSetOutputCallback(link, { _, _, _, _, out, context in
            guard let context else { return kCVReturnError }
            let controller = Unmanaged<Controller>.fromOpaque(context).takeUnretainedValue()
            controller.timingCallbacks.increment()
            out.pointee = 0
            return kCVReturnSuccess
        }, Unmanaged.passUnretained(self).toOpaque())
        guard result == kCVReturnSuccess, CVDisplayLinkStart(link) == kCVReturnSuccess else {
            throw ToolError.connectionFailed("Dell display-link start failed")
        }
        publishStatus()
    }

    private func stopTimingLink() {
        if let link = timingLink, CVDisplayLinkIsRunning(link) { CVDisplayLinkStop(link) }
        timingLink = nil
        timingDisplayID = nil
        publishStatus()
    }
}


private var retainedController: Controller?

private func usage() {
    print("""
    dellsmooth daemon                       Run capture daemon; no menu bar
    dellsmooth status [--json]             Read daemon state
    dellsmooth wait [--json]               Wait up to 10s for a complete frame
    dellsmooth pause|resume|restart|quit    Control capture daemon
    dellsmooth probe init                  App/display initialization only
    dellsmooth probe create                Create Dell display link; do not start
    dellsmooth probe start                 Start no-drawing timing callbacks
    dellsmooth probe stop                  Stop and release the timing link
    """)
}

@MainActor
func runCommand() {
    do {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.isEmpty || arguments == ["help"] || arguments == ["--help"] { usage(); exit(0) }
        if arguments[0] == "daemon" {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let controller = Controller()
            retainedController = controller
            try controller.startDaemon()
            app.run()
            exit(0)
        }
        if arguments[0] == "probe" {
            let valid = ["init", "create", "start", "stop"]
            guard arguments.count == 2, valid.contains(arguments[1]) else {
                throw ToolError.invalidCommand("probe requires init, create, start, or stop")
            }
            exit(try runClient(["probe-" + arguments[1]]))
        }
        exit(try runClient(arguments))
    } catch {
        fputs("dellsmooth: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}

MainActor.assumeIsolated { runCommand() }

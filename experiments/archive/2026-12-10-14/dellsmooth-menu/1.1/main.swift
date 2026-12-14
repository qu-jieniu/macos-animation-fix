import AppKit
@preconcurrency import ScreenCaptureKit
import CoreMedia
import Darwin

final class DellSmooth: NSObject, NSApplicationDelegate, SCStreamDelegate, SCStreamOutput {
    private enum Phase { case idle, preparing, starting, running, stopping }
    private var phase = Phase.idle
    private var capture: SCStream?
    private var enabled = true
    private var quitting = false
    private var revision = 0
    private var captureRevision = 0
    private var completeFrames = 0
    private var failures = 0
    private var nextStart = Date.distantPast
    private var pending: DispatchWorkItem?
    private var detail = "Starting"
    private var status: NSStatusItem!
    private var stateItem: NSMenuItem!
    private var enabledItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        stateItem = NSMenuItem(title: "Starting", action: nil, keyEquivalent: "")
        menu.addItem(stateItem)
        menu.addItem(.separator())
        enabledItem = NSMenuItem(title: "Enabled", action: #selector(toggle), keyEquivalent: "")
        enabledItem.target = self
        menu.addItem(enabledItem)
        let restart = NSMenuItem(title: "Restart capture", action: #selector(restartManually), keyEquivalent: "")
        restart.target = self
        menu.addItem(restart)
        let settings = NSMenuItem(title: "Screen Recording settings…", action: #selector(openSettings), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit DellSmooth", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        status.menu = menu

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(environmentChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(environmentChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        updateMenu()
        reconcile()
    }

    private func updateMenu() {
        let active = phase == .running && completeFrames > 0
        enabledItem.state = enabled ? .on : .off
        status.button?.title = active ? "Dell✓" : (enabled ? "Dell…" : "Dell–")
        status.button?.toolTip = "DellSmooth: \(detail)"
        stateItem.title = detail
    }

    @objc private func toggle() {
        enabled.toggle()
        revision += 1
        failures = 0
        nextStart = .distantPast
        pending?.cancel()
        if !enabled { detail = "Paused — capture off" }
        updateMenu()
        reconcile()
    }

    @objc private func restartManually() {
        enabled = true
        failures = 0
        requestRestart(delay: 0)
    }

    @objc private func environmentChanged() {
        guard enabled, !quitting else { return }
        failures = 0
        requestRestart(delay: 2)
    }

    private func requestRestart(delay: TimeInterval) {
        revision += 1
        nextStart = Date().addingTimeInterval(delay)
        pending?.cancel()
        detail = "Restarting capture"
        updateMenu()
        reconcile()
    }

    private func reconcile() {
        switch phase {
        case .preparing, .starting, .stopping:
            return // Finish the in-flight operation before starting another one.
        case .running:
            if quitting || !enabled || captureRevision != revision { stopCurrent() }
        case .idle:
            if quitting { NSApp.terminate(nil); return }
            guard enabled else { updateMenu(); return }
            let delay = nextStart.timeIntervalSinceNow
            if delay > 0 {
                pending?.cancel()
                let work = DispatchWorkItem { [weak self] in self?.reconcile() }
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
        updateMenu()
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            phase = .idle
            enabled = false
            detail = "Screen Recording permission required"
            updateMenu()
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Allow DellSmooth to capture the Dell display"
            alert.informativeText = "This workaround discards tiny frames locally; no video or audio is saved. Enable DellSmooth in Screen Recording settings, then quit and reopen DellSmooth if macOS requests it."
            alert.addButton(withTitle: "Open Settings")
            alert.addButton(withTitle: "Not Now")
            if alert.runModal() == .alertFirstButtonReturn { openSettings() }
            return
        }
        let screens = NSScreen.screens.filter { $0.localizedName.localizedCaseInsensitiveContains("U3219Q") }
        guard screens.count == 1,
              let number = screens[0].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            phase = .idle
            detail = "Waiting for one Dell U3219Q — capture off"
            updateMenu()
            return
        }
        let displayID = number.uint32Value
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            DispatchQueue.main.async {
                guard self.phase == .preparing else { return }
                guard token == self.revision, self.enabled, !self.quitting else {
                    self.phase = .idle
                    self.reconcile()
                    return
                }
                if let error { self.failed("Display enumeration: \(error.localizedDescription)"); return }
                guard let display = content?.displays.first(where: { $0.displayID == displayID }) else {
                    self.failed("Dell display unavailable")
                    return
                }
                self.startCapture(display: display, token: token)
            }
        }
    }

    private func startCapture(display: SCDisplay, token: Int) {
        let configuration = SCStreamConfiguration()
        configuration.width = 36
        configuration.height = 64
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        configuration.queueDepth = 3
        configuration.showsCursor = true
        configuration.capturesAudio = false
        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []),
                              configuration: configuration, delegate: self)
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
        updateMenu()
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
                self.updateMenu()
                self.reconcile()
            }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard completeFrames == 0, stream === capture, outputType == .screen, CMSampleBufferIsValid(sampleBuffer),
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: rawStatus) == .complete,
              CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
        // Validate only the first frame. All pixel content is discarded.
        completeFrames = 1
        failures = 0
        if phase == .running {
            detail = "Active — Dell 36×64, ≤1 FPS; cursor included, frames discarded"
            updateMenu()
        }
    }

    private func stopCurrent() {
        guard let stream = capture else { phase = .idle; reconcile(); return }
        phase = .stopping
        detail = "Stopping capture"
        updateMenu()
        stream.stopCapture { error in
            DispatchQueue.main.async {
                guard self.capture === stream else { return }
                self.capture = nil
                self.phase = .idle
                if let error {
                    self.detail = "Capture stop failed: \(error.localizedDescription)"
                    self.updateMenu()
                    exit(1) // Process teardown also releases the capture session.
                }
                self.detail = self.enabled ? "Preparing capture" : "Paused — capture off"
                self.updateMenu()
                self.reconcile()
            }
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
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
            updateMenu()
            reconcile()
        } else {
            enabled = false
            updateMenu()
        }
    }

    @objc private func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    @objc private func quit() {
        quitting = true
        enabled = false
        revision += 1
        pending?.cancel()
        reconcile()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { exit(1) }
    }
}

let app = NSApplication.shared
let delegate = DellSmooth()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

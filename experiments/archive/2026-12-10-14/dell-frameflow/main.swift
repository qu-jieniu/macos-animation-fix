import AppKit
@preconcurrency import ScreenCaptureKit
import CoreMedia
import Darwin

setbuf(stdout, nil)

final class FrameFlow: NSObject, NSApplicationDelegate, SCStreamDelegate, SCStreamOutput {
    private typealias FlagQuery = @convention(c) () -> UInt32
    private typealias ConnectionQuery = @convention(c) () -> UInt32
    private typealias SpaceQuery = @convention(c) (UInt32) -> Int32
    private let phases: [(String, Int64, Double)] = [("NORMAL_A", 1, 30), ("QUIET", 3600, 60), ("NORMAL_B", 1, 30)]
    private var drawn: FlagQuery!
    private var visible: FlagQuery!
    private var connection: ConnectionQuery!
    private var spaceMode: SpaceQuery!
    private var capture: SCStream?
    private var running = false
    private var firstComplete = false
    private var quitting = false
    private var index = -1
    private var collecting = false
    private var started: UInt64 = 0
    private var frameCounts = Array(repeating: 0, count: 10)
    private var cursorCounts = Array(repeating: 0, count: 8)
    private var timer: Timer?
    private var status: NSStatusItem!
    private var stateItem: NSMenuItem!
    private let clock = ISO8601DateFormatter()

    private func mark(_ text: String) { print("\(clock.string(from: Date())) \(text)") }
    private var settled: Bool { DispatchTime.now().uptimeNanoseconds - started >= 2_000_000_000 }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "FrameFlow: preparing"
        let menu = NSMenu()
        stateItem = NSMenuItem(title: "Preparing", action: nil, keyEquivalent: "")
        menu.addItem(stateItem)
        let quit = NSMenuItem(title: "Abort test and restore DellSmooth", action: #selector(abort), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        status.menu = menu
        guard let h = dlopen(nil, RTLD_LAZY), let d = dlsym(h, "CGCursorIsDrawnInFramebuffer"), let v = dlsym(h, "CGCursorIsVisible"),
              let c = dlsym(h, "CGSMainConnectionID"), let s = dlsym(h, "CGSGetSpaceManagementMode") else { fail("Read-only state queries unavailable"); return }
        drawn = unsafeBitCast(d, to: FlagQuery.self)
        visible = unsafeBitCast(v, to: FlagQuery.self)
        connection = unsafeBitCast(c, to: ConnectionQuery.self)
        spaceMode = unsafeBitCast(s, to: SpaceQuery.self)
        guard spaceMode(connection()) == 1 else { fail("Separate Spaces must remain enabled"); return }
        guard CGPreflightScreenCaptureAccess() else { fail("Temporary capture permission unavailable; no grant requested"); return }
        let screens = NSScreen.screens.filter { $0.localizedName.localizedCaseInsensitiveContains("U3219Q") }
        guard screens.count == 1, let number = screens[0].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { fail("Dell not uniquely available"); return }
        let id = number.uint32Value
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            DispatchQueue.main.async {
                if let error { self.fail("Display enumeration: \(error.localizedDescription)"); return }
                guard let display = content?.displays.first(where: { $0.displayID == id }) else { self.fail("Dell unavailable for capture"); return }
                let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: self.configuration(seconds: 1), delegate: self)
                do { try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main) }
                catch { self.fail("Frame sink: \(error.localizedDescription)"); return }
                self.capture = stream
                let t = Timer(timeInterval: 0.25, repeats: true) { [weak owner = self] _ in owner?.sampleCursor() }
                self.timer = t
                RunLoop.main.add(t, forMode: .common)
                stream.startCapture { error in
                    DispatchQueue.main.async {
                        if let error { self.fail("Capture start: \(error.localizedDescription)"); return }
                        self.running = true
                        if self.firstComplete { self.beginFirstPhase() }
                    }
                }
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 180) { fputs("ERROR: experiment deadline exceeded\n", stderr); exit(1) }
    }

    private func configuration(seconds: Int64) -> SCStreamConfiguration {
        let c = SCStreamConfiguration()
        c.width = 36
        c.height = 64
        c.minimumFrameInterval = CMTime(value: seconds, timescale: 1)
        c.queueDepth = 3
        c.showsCursor = true
        c.capturesAudio = false
        return c
    }

    private func beginFirstPhase() {
        guard index == -1, !quitting else { return }
        mark("FIRST_COMPLETE_FRAME_VERIFIED: Dell36x64; one SCStream; showsCursor=true throughout; all samples discarded")
        index = 0
        beginPhase()
    }

    private func beginPhase() {
        guard !quitting else { return }
        guard spaceMode(connection()) == 1 else { fail("Spaces mode changed; comparison invalid"); return }
        frameCounts = Array(repeating: 0, count: 10)
        cursorCounts = Array(repeating: 0, count: 8)
        started = DispatchTime.now().uptimeNanoseconds
        collecting = true
        let p = phases[index]
        status.button?.title = "FrameFlow: \(p.0)"
        stateItem.title = "\(p.0): requested interval \(p.1)s; cursor included"
        mark("PHASE_BEGIN: \(p.0); requestedIntervalSeconds=\(p.1); durationSeconds=\(p.2); spacesMode=1; showsCursor=true")
        if index > 0 {
            let key = index == 1 ? "com.jieniu.frameflow.20261211.1.quiet" : "com.jieniu.frameflow.20261211.1.normal"
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(rawValue: key as CFString), nil, nil, true)
        }
        let expected = index
        DispatchQueue.main.asyncAfter(deadline: .now() + p.2) { if self.index == expected && !self.quitting { self.advance() } }
    }

    private func advance() {
        collecting = false
        let f = frameCounts
        let c = cursorCounts
        mark("PHASE_END: \(phases[index].0)")
        print("FRAMES phase=\(phases[index].0) callbacks=\(f[0]) complete=\(f[1]) idle=\(f[2]) other=\(f[3]) invalid=\(f[4]) settledCallbacks=\(f[5]) settledComplete=\(f[6]) settledIdle=\(f[7]) settledOther=\(f[8]) settledInvalid=\(f[9])")
        print("CURSOR phase=\(phases[index].0) visibleNotFramebuffer=\(c[0]) visibleFramebuffer=\(c[1]) hiddenNotFramebuffer=\(c[2]) hiddenFramebuffer=\(c[3]) settledVisibleNotFramebuffer=\(c[4]) settledVisibleFramebuffer=\(c[5]) settledHiddenNotFramebuffer=\(c[6]) settledHiddenFramebuffer=\(c[7])")
        index += 1
        if index == phases.count { finish(); return }
        guard let capture else { fail("Capture session lost"); return }
        mark("UPDATE_REQUESTED: minimumFrameInterval=CMTime(value:\(phases[index].1), timescale:1)")
        capture.updateConfiguration(configuration(seconds: phases[index].1)) { error in
            DispatchQueue.main.async {
                if let error { self.fail("Interval update: \(error.localizedDescription)"); return }
                self.beginPhase()
            }
        }
    }

    private func sampleCursor() {
        guard collecting else { return }
        let fb = drawn!() != 0
        let vis = visible!() != 0
        let bin = (vis ? 0 : 2) + (fb ? 1 : 0)
        cursorCounts[bin] += 1
        if settled { cursorCounts[bin + 4] += 1 }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard stream === capture, type == .screen else { return }
        var bin = 4
        if CMSampleBufferIsValid(buffer),
           let a = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
           let raw = a.first?[.status] as? Int {
            if SCFrameStatus(rawValue: raw) == .complete && CMSampleBufferGetImageBuffer(buffer) != nil { bin = 1 }
            else if SCFrameStatus(rawValue: raw) == .idle { bin = 2 }
            else { bin = 3 }
        }
        if collecting {
            frameCounts[0] += 1
            frameCounts[bin] += 1
            if settled { frameCounts[5] += 1; frameCounts[bin + 5] += 1 }
        }
        if bin == 1 && !firstComplete {
            firstComplete = true
            if running { beginFirstPhase() }
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { if !self.quitting { self.fail("Unexpected capture stop: \(error.localizedDescription)") } }
    }
    @objc private func displayChanged() { fail("Display configuration changed; comparison invalid") }
    @objc private func abort() { mark("ABORTED_BY_USER"); finish() }
    private func finish() {
        quitting = true
        collecting = false
        timer?.invalidate()
        if running, let capture {
            capture.stopCapture { error in
                DispatchQueue.main.async {
                    if let error { self.fail("Capture stop: \(error.localizedDescription)"); return }
                    self.mark("EXPERIMENT_CLOSED")
                    NSApp.terminate(nil)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { exit(1) }
        } else { NSApp.terminate(nil) }
    }
    private func fail(_ text: String) { mark("ERROR: \(text)"); exit(1) }
}

let app = NSApplication.shared
let delegate = FrameFlow()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

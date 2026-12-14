import AppKit
@preconcurrency import ScreenCaptureKit
import CoreMedia
import Darwin

setbuf(stdout, nil)

final class CursorCause: NSObject, NSApplicationDelegate, SCStreamDelegate, SCStreamOutput {
    private enum Mode { case off, excluded, included }
    private struct Stage { let name: String; let mode: Mode; let seconds: Double }
    private let stages = [
        Stage(name: "OFF_BEFORE", mode: .off, seconds: 10),
        Stage(name: "EXCLUDED_A", mode: .excluded, seconds: 20),
        Stage(name: "INCLUDED_A", mode: .included, seconds: 30),
        Stage(name: "EXCLUDED_B", mode: .excluded, seconds: 20),
        Stage(name: "INCLUDED_B", mode: .included, seconds: 20),
        Stage(name: "OFF_AFTER", mode: .off, seconds: 10)
    ]
    private typealias BoolQuery = @convention(c) () -> UInt32
    private typealias ConnectionQuery = @convention(c) () -> UInt32
    private typealias SpaceQuery = @convention(c) (UInt32) -> Int32
    private var drawn: BoolQuery!
    private var visible: BoolQuery!
    private var connection: ConnectionQuery!
    private var spaceMode: SpaceQuery!
    private var counts: [Int] = []
    private var stream: SCStream?
    private var display: SCDisplay!
    private var running = false
    private var awaitingFirstFrame = false
    private var quitting = false
    private var index = -1
    private var collecting = false
    private var phaseStart: UInt64 = 0
    private var completeFrames = 0
    private var lastStateSet = false
    private var lastDrawn = false
    private var lastVisible = false
    private var sampler: Timer?
    private var status: NSStatusItem!
    private var stateItem: NSMenuItem!
    private let clock = ISO8601DateFormatter()

    private func mark(_ message: String) { print("\(clock.string(from: Date())) \(message)") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "CursorTest: preparing"
        let menu = NSMenu()
        stateItem = NSMenuItem(title: "Preparing", action: nil, keyEquivalent: "")
        menu.addItem(stateItem)
        let quit = NSMenuItem(title: "Abort test and restore DellSmooth", action: #selector(abort), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        status.menu = menu
        guard let handle = dlopen(nil, RTLD_LAZY),
              let d = dlsym(handle, "CGCursorIsDrawnInFramebuffer"),
              let v = dlsym(handle, "CGCursorIsVisible"),
              let c = dlsym(handle, "CGSMainConnectionID"),
              let s = dlsym(handle, "CGSGetSpaceManagementMode") else { fail("Read-only query API unavailable"); return }
        drawn = unsafeBitCast(d, to: BoolQuery.self)
        visible = unsafeBitCast(v, to: BoolQuery.self)
        connection = unsafeBitCast(c, to: ConnectionQuery.self)
        spaceMode = unsafeBitCast(s, to: SpaceQuery.self)
        guard CGPreflightScreenCaptureAccess() else { fail("Temporary test lacks screen-capture permission; no grant was requested"); return }
        let allScreens = NSScreen.screens
        let dell = allScreens.filter { $0.localizedName.localizedCaseInsensitiveContains("U3219Q") }
        guard dell.count == 1,
              let number = dell[0].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { fail("Dell display not uniquely available"); return }
        let displayID = number.uint32Value
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            DispatchQueue.main.async {
                if let error { self.fail("Display enumeration: \(error.localizedDescription)"); return }
                guard let display = content?.displays.first(where: { $0.displayID == displayID }) else { self.fail("Dell unavailable for capture"); return }
                self.display = display
                let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.sample() }
                self.sampler = timer
                RunLoop.main.add(timer, forMode: .common)
                self.mark("TEST_BEGIN: Dell displayID=\(displayID); one SCStream; 36x64; <=1 FPS; no audio; frames discarded")
                self.advance()
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 180) {
            fputs("ERROR: experiment deadline exceeded\n", stderr)
            exit(1)
        }
    }

    private func configuration(_ mode: Mode) -> SCStreamConfiguration {
        let c = SCStreamConfiguration()
        c.width = 36
        c.height = 64
        c.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        c.queueDepth = 3
        c.capturesAudio = false
        c.showsCursor = mode == .included
        return c
    }

    private func advance() {
        guard !quitting else { return }
        if collecting { report(); collecting = false }
        index += 1
        guard index < stages.count else {
            sampler?.invalidate()
            mark("TEST_FINISHED: all phases complete; no pixel content retained")
            NSApp.terminate(nil)
            return
        }
        guard spaceMode(connection()) == 1 else { fail("Separate Spaces changed; comparison invalid"); return }
        let stage = stages[index]
        if stage.mode == .off {
            guard let stream else { beginPhase(); return }
            stream.stopCapture { error in
                DispatchQueue.main.async {
                    if let error { self.fail("Capture stop: \(error.localizedDescription)"); return }
                    self.running = false
                    self.stream = nil
                    self.beginPhase()
                }
            }
        } else if let stream {
            mark("UPDATE_REQUESTED: \(stage.name); showsCursor=\(stage.mode == .included)")
            stream.updateConfiguration(configuration(stage.mode)) { error in
                DispatchQueue.main.async {
                    if let error { self.fail("Live configuration update: \(error.localizedDescription)"); return }
                    self.beginPhase()
                }
            }
        } else {
            let s = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: configuration(stage.mode), delegate: self)
            do { try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main) }
            catch { fail("Frame sink: \(error.localizedDescription)"); return }
            stream = s
            awaitingFirstFrame = true
            completeFrames = 0
            s.startCapture { error in
                DispatchQueue.main.async {
                    if let error { self.fail("Capture start: \(error.localizedDescription)"); return }
                    self.running = true
                    if self.completeFrames > 0 && self.awaitingFirstFrame {
                        self.awaitingFirstFrame = false
                        self.beginPhase()
                    }
                }
            }
        }
    }

    private func beginPhase() {
        guard !quitting else { return }
        let stage = stages[index]
        counts = Array(repeating: 0, count: 8)
        completeFrames = 0
        lastStateSet = false
        phaseStart = DispatchTime.now().uptimeNanoseconds
        collecting = true
        status.button?.title = "CursorTest: \(stage.name)"
        stateItem.title = "\(stage.name) — \(Int(stage.seconds)) seconds"
        mark("PHASE_BEGIN: \(stage.name); capture=\(running); showsCursor=\(stage.mode == .included); spacesMode=1")
        let expected = index
        DispatchQueue.main.asyncAfter(deadline: .now() + stage.seconds) {
            if !self.quitting && self.index == expected { self.advance() }
        }
    }

    private func sample() {
        guard collecting, !quitting else { return }
        let fb = drawn!() != 0
        let vis = visible!() != 0
        let bin = (vis ? 0 : 2) + (fb ? 1 : 0)
        counts[bin] += 1
        let elapsed = DispatchTime.now().uptimeNanoseconds - phaseStart
        if elapsed >= 2_000_000_000 { counts[bin + 4] += 1 }
        if !lastStateSet || fb != lastDrawn || vis != lastVisible {
            mark("STATE: phase=\(stages[index].name); globalFramebufferUnion=\(fb); visible=\(vis)")
            lastStateSet = true
            lastDrawn = fb
            lastVisible = vis
        }
    }

    private func report() {
        mark("PHASE_END: \(stages[index].name); completeFrames=\(completeFrames)")
        print("COUNTS phase=\(stages[index].name) visibleNotFramebuffer=\(counts[0]) visibleFramebuffer=\(counts[1]) hiddenNotFramebuffer=\(counts[2]) hiddenFramebuffer=\(counts[3]) settledVisibleNotFramebuffer=\(counts[4]) settledVisibleFramebuffer=\(counts[5]) settledHiddenNotFramebuffer=\(counts[6]) settledHiddenFramebuffer=\(counts[7])")
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard stream === self.stream, type == .screen, CMSampleBufferIsValid(buffer),
              let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              CMSampleBufferGetImageBuffer(buffer) != nil else { return }
        completeFrames += 1
        if awaitingFirstFrame && running { awaitingFirstFrame = false; beginPhase() }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { if !self.quitting { self.fail("Unexpected capture stop: \(error.localizedDescription)") } }
    }

    @objc private func displayChanged() { fail("Display configuration changed; experiment aborted") }
    @objc private func abort() {
        quitting = true
        sampler?.invalidate()
        mark("TEST_ABORTED_BY_USER")
        if running, let stream {
            stream.stopCapture { _ in DispatchQueue.main.async { NSApp.terminate(nil) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { exit(1) }
        } else { NSApp.terminate(nil) }
    }
    private func fail(_ message: String) { mark("ERROR: \(message)"); exit(1) }
}

let app = NSApplication.shared
let delegate = CursorCause()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

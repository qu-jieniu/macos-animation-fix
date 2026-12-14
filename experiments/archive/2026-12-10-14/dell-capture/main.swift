import AppKit
@preconcurrency import ScreenCaptureKit
import CoreMedia
import CoreVideo
import Darwin

setbuf(stdout, nil)

final class DellCaptureProbe: NSObject, NSApplicationDelegate, SCStreamDelegate, SCStreamOutput {
    private var capture: SCStream?
    private var status: NSStatusItem!
    private var running = false
    private var stopping = false
    private var completeFrames = 0
    private let clock = ISO8601DateFormatter()

    private func mark(_ message: String) {
        print("\(clock.string(from: Date())) \(message)")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "DellTest: ready"
        let menu = NSMenu()
        let quitItem = NSMenuItem(title: "Stop test and quit", action: #selector(quitTest), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        status.menu = menu
        mark("PROBE_READY")

        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            mark("PERMISSION_REQUIRED: grant DellCaptureProbe Screen Recording access, then relaunch this same app")
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            NSApp.terminate(nil)
            return
        }
        let candidates = NSScreen.screens.filter { $0.localizedName.localizedCaseInsensitiveContains("Dell") }
        guard candidates.count == 1,
              let number = candidates[0].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            fail("Exactly one Dell display is required; refusing to capture another display")
            return
        }
        let displayID = number.uint32Value
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            DispatchQueue.main.async {
                if let error { self.fail("Display enumeration failed: \(error.localizedDescription)"); return }
                guard let display = content?.displays.first(where: { $0.displayID == displayID }) else {
                    self.fail("Dell display is not available for capture")
                    return
                }
                self.prepare(display)
            }
        }
    }

    private func prepare(_ display: SCDisplay) {
        let configuration = SCStreamConfiguration()
        configuration.width = 36
        configuration.height = 64
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        configuration.queueDepth = 3
        configuration.showsCursor = false
        configuration.capturesAudio = false
        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []),
                              configuration: configuration, delegate: self)
        do {
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
        } catch {
            fail("Cannot attach frame sink: \(error.localizedDescription)")
            return
        }
        capture = stream
        mark("PREPARED: Dell displayID=\(display.displayID), 36x64, maximum 1 FPS, no audio/cursor, no frame storage")
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Diskless Dell animation test"
        alert.informativeText = "Test Dell animations throughout: 10 seconds with capture OFF, then 90 seconds with capture ON, then 20 seconds OFF. Watch the DellTest menu-bar label for the phase. Frames are discarded in memory; no video or trace is saved. A macOS screen-recording indicator is expected. You can stop from the DellTest menu."
        alert.addButton(withTitle: "Start")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else {
            mark("CANCELLED: capture never started")
            NSApp.terminate(nil)
            return
        }
        status.button?.title = "DellTest: OFF 10s"
        mark("BASELINE_BEGIN: capture OFF for 10 seconds")
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.startCapture() }
    }

    private func startCapture() {
        guard let capture, !stopping else { return }
        capture.startCapture { error in
            DispatchQueue.main.async {
                if let error { self.fail("Capture start failed: \(error.localizedDescription)"); return }
                self.running = true
                self.status.button?.title = "DellTest: ON 90s"
                self.mark("CAPTURE_ACTIVE: maximum 1 FPS for 90 seconds")
                CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                    CFNotificationName(rawValue: "com.jieniu.dell.capture.20261211.1.active" as CFString), nil, nil, true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 90) {
                    self.stopCapture(postBaseline: true)
                }
            }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard stream === capture, outputType == .screen, CMSampleBufferIsValid(sampleBuffer),
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: rawStatus) == .complete,
              let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        completeFrames += 1
        if completeFrames == 1 {
            mark("FIRST_COMPLETE_FRAME: \(CVPixelBufferGetWidth(image))x\(CVPixelBufferGetHeight(image)); pixels discarded")
        }
        if completeFrames % 15 == 0 { mark("COMPLETE_FRAMES=\(completeFrames); pixels discarded") }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            if !self.stopping { self.fail("Capture stopped unexpectedly: \(error.localizedDescription)") }
        }
    }

    private func stopCapture(postBaseline: Bool) {
        guard !stopping else { return }
        stopping = true
        guard running, let capture else { NSApp.terminate(nil); return }
        mark("CAPTURE_STOP_REQUESTED")
        capture.stopCapture { error in
            DispatchQueue.main.async {
                if let error { self.fail("Capture stop failed: \(error.localizedDescription)"); return }
                self.capture = nil
                self.running = false
                self.mark("CAPTURE_STOPPED: completeFrames=\(self.completeFrames)")
                CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                    CFNotificationName(rawValue: "com.jieniu.dell.capture.20261211.1.stopped" as CFString), nil, nil, true)
                guard self.completeFrames > 0 else { self.fail("No complete frame was delivered; test is invalid"); return }
                if postBaseline {
                    self.status.button?.title = "DellTest: OFF 20s"
                    self.mark("POST_BASELINE_BEGIN: capture OFF for 20 seconds")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                        self.mark("TEST_FINISHED")
                        NSApp.terminate(nil)
                    }
                } else {
                    NSApp.terminate(nil)
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            if self.running { self.fail("Capture stop timed out") }
        }
    }

    @objc private func quitTest() {
        if !running {
            mark("USER_QUIT")
            NSApp.terminate(nil)
        } else {
            stopCapture(postBaseline: false)
        }
    }
    private func fail(_ message: String) {
        mark("ERROR: \(message)")
        exit(1)
    }
}

let app = NSApplication.shared
let delegate = DellCaptureProbe()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

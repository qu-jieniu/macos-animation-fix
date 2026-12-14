import AppKit
import QuartzCore
import CoreVideo

// Read-only diagnostic counters from the installed QuartzCore client interface.
// No server flags, render operations, or compositor mutations are requested.
@_silgen_name("CARenderServerGetServerPort")
func CARenderServerGetServerPort(_ name: UnsafePointer<CChar>?) -> mach_port_t
@_silgen_name("CARenderServerGetFrameCounterByIndex")
func CARenderServerGetFrameCounterByIndex(_ port: mach_port_t, _ index: UInt32) -> UInt64
@_silgen_name("CARenderServerGetDirtyFrameCountByIndex")
func CARenderServerGetDirtyFrameCountByIndex(_ port: mach_port_t, _ index: UInt32) -> UInt64

final class Measure: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var content: NSView!
    var marker: CALayer!
    var runningLink: CVDisplayLink?
    var timer: Timer?
    var start = CACurrentMediaTime()
    var intervals: [Double] = []
    var callbackCount = 0
    var startTime = CACurrentMediaTime()
    var firstCallback = CACurrentMediaTime()
    var lastCallback = CACurrentMediaTime()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let screens = NSScreen.screens.filter { $0.localizedName.localizedCaseInsensitiveContains("U3219Q") }
        guard screens.count == 1,
              let number = screens[0].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            fputs("MEASURE_ERROR: one Dell U3219Q required\n", stderr)
            exit(2)
        }
        let id = number.uint32Value
        let renderIndex: UInt32 = 0 // Diagnostic ordering; all available indices are sampled below.
        let arguments = CommandLine.arguments
        let mode = arguments.count == 2 ? arguments[1] : "plain"
        guard ["plain", "pulse", "link"].contains(mode) else { exit(2) }
        let frame = screens[0].visibleFrame
        let rect = NSRect(x: frame.midX - 180, y: frame.midY - 80, width: 360, height: 160)
        window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false, screen: screens[0])
        window.level = .statusBar
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        content = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 160))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.clear.cgColor
        window.contentView = content
        marker = CALayer()
        marker.frame = CGRect(x: 0, y: 20, width: 30, height: 30)
        marker.cornerRadius = 6
        marker.backgroundColor = NSColor.systemBlue.cgColor
        content.layer?.addSublayer(marker)
        window.orderFrontRegardless()

        var link: CVDisplayLink?
        guard CVDisplayLinkCreateWithCGDisplay(id, &link) == kCVReturnSuccess, let link else {
            fputs("MEASURE_ERROR: display-link creation failed\n", stderr)
            exit(3)
        }
        runningLink = link
        guard CVDisplayLinkGetCurrentCGDisplay(link) == id else { exit(3) }
        if mode != "plain" {
            let opaque = Unmanaged.passUnretained(self).toOpaque()
            let result = CVDisplayLinkSetOutputCallback(link, { _, _, _, _, out, context in
                guard let context else { return kCVReturnError }
                let this = Unmanaged<Measure>.fromOpaque(context).takeUnretainedValue()
                this.callbackCount += 1
                let time = CACurrentMediaTime()
                if this.callbackCount > 1 { this.intervals.append((time - this.lastCallback) * 1000) }
                this.lastCallback = time
                out.pointee = 0
                return kCVReturnSuccess
            }, opaque)
            guard result == kCVReturnSuccess else { exit(3) }
            guard CVDisplayLinkStart(link) == kCVReturnSuccess else { exit(3) }
            startTime = CACurrentMediaTime()
            print("MEASURE_PHASE: \(mode == "pulse" ? "timing started" : "timing persistent")")
            fflush(stdout)
        }
        if mode == "pulse" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                CVDisplayLinkStop(link)
                print("MEASURE_PHASE: timing stopped; callbacks=\(self.callbackCount)")
                fflush(stdout)
            }
        }
        start = CACurrentMediaTime()
        let total = mode == "plain" ? 10.0 : 14.0
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.animate(id: id, renderIndex: renderIndex)
        }
        RunLoop.main.add(timer!, forMode: .common)
        DispatchQueue.main.asyncAfter(deadline: .now() + total) { self.finish(id: id) }
    }

    func animate(id: CGDirectDisplayID, renderIndex: UInt32) {
        let elapsed = CACurrentMediaTime() - start
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        marker.position = CGPoint(x: 15 + 150 * (1 + sin(elapsed * .pi * 2)), y: 35)
        CATransaction.commit()
        CATransaction.flush()
        let port = CARenderServerGetServerPort(nil)
        let dirty = CARenderServerGetDirtyFrameCountByIndex(port, renderIndex)
        let frames = CARenderServerGetFrameCounterByIndex(port, renderIndex)
        if elapsed > 1 {
            var counts = ""
            for index in UInt32(0)..<4 {
                counts += " index\(index)=\(CARenderServerGetFrameCounterByIndex(port, index))"
            }
            print("SAMPLE t=\(String(format: "%.3f", elapsed)) display=\(id) render_index=\(renderIndex) dirty=\(dirty) frames=\(frames) callbacks=\(callbackCount)\(counts)")
            fflush(stdout)
        }
    }

    func finish(id: CGDirectDisplayID) {
        timer?.invalidate()
        let suffix = intervals.dropFirst(max(0, intervals.count - 120))
        let sorted = suffix.sorted()
        let mean = suffix.isEmpty ? 0 : suffix.reduce(0, +) / Double(suffix.count)
        let max = sorted.last ?? 0
        print("MEASURE_DONE: display=\(id) callbacks=\(callbackCount) mean_callback_interval_ms=\(mean) max_callback_interval_ms=\(max)")
        print("NOTE: callback rate is not presented-content FPS. Dirty/frame counters are diagnostic metadata.")
        fflush(stdout)
        if let link = runningLink, CVDisplayLinkIsRunning(link) { CVDisplayLinkStop(link) }
        runningLink = nil
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let link = runningLink, CVDisplayLinkIsRunning(link) { CVDisplayLinkStop(link) }
    }
}

let app = NSApplication.shared
let delegate = Measure()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

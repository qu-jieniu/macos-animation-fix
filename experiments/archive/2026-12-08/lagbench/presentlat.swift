// Measures Metal drawable present latency (commit -> on-glass) for a window on a chosen screen.
// Usage: swift presentlat.swift <screenNameSubstring> <seconds> [resize]
import AppKit
import Metal
import QuartzCore

let args = CommandLine.arguments
let screenMatch = args.count > 1 ? args[1] : "DELL"
let seconds = args.count > 2 ? Double(args[2])! : 5
let doResize = args.count > 3 && args[3] == "resize"

final class Bench: NSObject {
    let device = MTLCreateSystemDefaultDevice()!
    lazy var queue = device.makeCommandQueue()!
    let layer = CAMetalLayer()
    var window: NSWindow!
    var latencies: [Double] = []      // ms, commit -> presented
    var presents: [Double] = []       // presented host times (s)
    var dropped = 0
    var frame = 0
    var start = CACurrentMediaTime()
    var baseFrame = NSRect.zero

    func run(on screen: NSScreen) {
        let vf = screen.visibleFrame
        baseFrame = NSRect(x: vf.minX + 40, y: vf.minY + 200, width: min(900, vf.width - 80), height: min(1200, vf.height - 300))
        window = NSWindow(contentRect: baseFrame, styleMask: [.titled, .resizable], backing: .buffered, defer: false, screen: screen)
        window.title = "presentlat"
        let v = NSView(frame: NSRect(origin: .zero, size: baseFrame.size))
        v.wantsLayer = true
        layer.device = device
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = true
        layer.contentsScale = screen.backingScaleFactor
        layer.displaySyncEnabled = true
        layer.maximumDrawableCount = 3
        v.layer = layer
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        window.contentView = v
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        let link = v.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        start = CACurrentMediaTime()
    }

    @objc func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if now - start > seconds { finish(); return }
        frame += 1
        if doResize && frame % 7 == 0 {
            var f = baseFrame
            if (frame / 7) % 2 == 0 { f.size.width -= 300; f.size.height -= 400 }
            window.setFrame(f, display: false)
        }
        let size = layer.bounds.size
        layer.drawableSize = CGSize(width: size.width * layer.contentsScale, height: size.height * layer.contentsScale)
        guard let drawable = layer.nextDrawable() else { dropped += 1; return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        let t = Double(frame % 60) / 60
        pass.colorAttachments[0].clearColor = MTLClearColor(red: t, green: 1 - t, blue: 0.5, alpha: 1)
        pass.colorAttachments[0].storeAction = .store
        let cb = queue.makeCommandBuffer()!
        cb.makeRenderCommandEncoder(descriptor: pass)!.endEncoding()
        let commit = CACurrentMediaTime()
        drawable.addPresentedHandler { [weak self] d in
            guard let self else { return }
            if d.presentedTime == 0 { self.dropped += 1; return }
            self.latencies.append((d.presentedTime - commit) * 1000)
            self.presents.append(d.presentedTime)
        }
        cb.present(drawable)
        cb.commit()
    }

    func finish() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let l = self.latencies.sorted()
            func pct(_ p: Double) -> Double { l.isEmpty ? .nan : l[min(l.count - 1, Int(Double(l.count) * p))] }
            let ints = zip(self.presents.dropFirst(), self.presents).map { ($0 - $1) * 1000 }
            let refresh = ints.sorted().dropFirst(ints.count / 2).first ?? .nan
            let long = ints.filter { $0 > refresh * 1.5 }.count
            let mean = l.reduce(0, +) / Double(max(l.count, 1))
            print(String(format: "frames=%d presented=%d dropped=%d median_interval=%.2fms long_gaps=%d lat_mean=%.2f p50=%.2f p95=%.2f p99=%.2f ms",
                         self.frame, l.count, self.dropped, refresh, long, mean, pct(0.5), pct(0.95), pct(0.99)))
            exit(0)
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
guard let screen = NSScreen.screens.first(where: { $0.localizedName.contains(screenMatch) }) else {
    print("screens:", NSScreen.screens.map { $0.localizedName }); exit(1)
}
let bench = Bench()
DispatchQueue.main.async { bench.run(on: screen) }
app.run()

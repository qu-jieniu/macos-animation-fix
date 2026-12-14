// cursor-cross: let the cursor leave a display where it overhangs its side neighbour.
//
// macOS only lets the cursor cross between side-by-side displays where their edges overlap. The
// portrait Dell is taller than the TV, so pushing right from its top or bottom strip hits a wall.
// This agent watches mouse movement; when the cursor sits on a display's left or right edge outside
// the neighbour's height and keeps moving into that edge, it moves the cursor onto the neighbour at
// the nearest height (clamp). Crossing where the edges overlap is left to macOS. Geometry is read
// live, so placement or rotation changes need no restart.
// Usage: cursor-cross [--verbose]
import AppKit

let verbose = CommandLine.arguments.contains("--verbose")
setvbuf(stdout, nil, _IOLBF, 0)
var lastJump = Date.distantPast

// Cocoa global coordinates (origin bottom-left of the primary screen, y up) -> Quartz (top-left, y down).
func quartz(_ p: NSPoint) -> CGPoint {
    CGPoint(x: p.x, y: NSScreen.screens[0].frame.height - p.y)
}

func screen(containing p: NSPoint) -> NSScreen? {
    NSScreen.screens.first { s in
        let f = s.frame
        return p.x >= f.minX - 1 && p.x <= f.maxX && p.y >= f.minY - 1 && p.y <= f.maxY
    }
}

func handle(_ event: NSEvent) {
    let dx = event.deltaX
    guard Date().timeIntervalSince(lastJump) > 0.05 else { return }
    let p = NSEvent.mouseLocation
    guard let side = screen(containing: p) else { return }
    if verbose && (abs(p.x - side.frame.maxX) < 3 || abs(p.x - side.frame.minX) < 3) {
        print(String(format: "edge %@ p=(%.2f,%.2f) dx=%.2f", side.localizedName, p.x, p.y, dx))
    }
    guard dx != 0 else { return }
    let f = side.frame
    let movingRight = dx > 0 && p.x >= f.maxX - 1
    let movingLeft = dx < 0 && p.x <= f.minX
    guard movingRight || movingLeft else { return }

    let edge = movingRight ? f.maxX : f.minX
    guard let next = NSScreen.screens.first(where: { s in
        s != side && abs((movingRight ? s.frame.minX : s.frame.maxX) - edge) < 1
    }) else { return }
    let n = next.frame
    // Inside the shared height macOS crosses on its own.
    if p.y >= n.minY && p.y < n.maxY { return }

    // Land a few points inside the neighbour so an auto-hidden Dock or menu bar isn't triggered.
    let inset: CGFloat = 6
    let target = NSPoint(
        x: movingRight ? n.minX + 1 : n.maxX - 2,
        y: min(max(p.y, n.minY + inset), n.maxY - inset)
    )
    CGWarpMouseCursorPosition(quartz(target))
    // Re-associate so the warp doesn't freeze the cursor for the default suppression interval.
    CGAssociateMouseAndMouseCursorPosition(1)
    lastJump = Date()
    if verbose {
        print("jump \(side.localizedName) (\(Int(p.x)),\(Int(p.y))) -> \(next.localizedName) (\(Int(target.x)),\(Int(target.y)))")
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
var seen = 0
_ = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { event in
    seen += 1
    handle(event)
}
if verbose {
    for s in NSScreen.screens { print("screen \(s.localizedName) frame \(s.frame)") }
    Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in print("mouse events seen: \(seen)") }
}
setvbuf(stdout, nil, _IOLBF, 0)
app.run()

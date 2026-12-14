// cursor-cross: make the cursor cross between side-by-side displays along their whole shared edge.
//
// macOS only lets the cursor cross where the edges of two displays overlap, and a taller display
// (the portrait Dell next to the TV) leaves walls at its top and bottom. A listen-only Quartz event
// tap sees every mouse movement, including pushes against an edge that no longer move the cursor.
// When the cursor sits on a left/right display edge and the movement continues into that edge, the
// cursor is moved onto the neighbour:
//   clamp         only outside the neighbour's height; same height elsewhere is left to macOS
//   always        at any height: same height, clamped to the neighbour (straight across)
//   proportional  at any height: the side's full height maps onto the neighbour's full height
// The landing point stays a few points inside the neighbour so an auto-hidden Dock or menu bar
// isn't triggered. Geometry is read on every event (Quartz global coordinates, y down).
// Usage: cursor-cross [clamp|always|proportional] [--verbose]
import CoreGraphics
import Foundation

let args = CommandLine.arguments.dropFirst()
let mode = args.first(where: { ["clamp", "always", "proportional"].contains($0) }) ?? "always"
let verbose = args.contains("--verbose")
setvbuf(stdout, nil, _IOLBF, 0)

let inset: CGFloat = 6
var lastJump: CFAbsoluteTime = 0

func displays() -> [CGRect] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &count)
    return ids.prefix(Int(count)).map { CGDisplayBounds($0) }
}

func handle(_ event: CGEvent) {
    let dx = CGFloat(event.getIntegerValueField(.mouseEventDeltaX))
    guard dx != 0, CFAbsoluteTimeGetCurrent() - lastJump > 0.08 else { return }
    let p = event.location
    let all = displays()
    // Half-open ranges so a point on the shared edge belongs to exactly one display.
    guard let side = all.first(where: { p.x >= $0.minX && p.x < $0.maxX && p.y >= $0.minY && p.y < $0.maxY })
    else { return }
    if verbose && dx > 0 && side.maxX - p.x < 60 {
        print(String(format: "near right edge (%.1f,%.1f) dx=%.0f", p.x, p.y, dx))
    }
    let right = dx > 0 && p.x >= side.maxX - 1.5
    let left = dx < 0 && p.x <= side.minX + 0.5
    guard right || left else { return }
    let edge = right ? side.maxX : side.minX
    guard let n = all.first(where: { $0 != side && abs((right ? $0.minX : $0.maxX) - edge) < 1 }) else { return }

    let inside = p.y >= n.minY && p.y < n.maxY
    if verbose { print(String(format: "push %@ at (%.1f,%.1f) dx=%.0f %@", right ? "right" : "left", p.x, p.y, dx, inside ? "overlap" : "dead strip")) }
    if mode == "clamp" && inside { return }

    var y: CGFloat
    if mode == "proportional" {
        y = n.minY + (p.y - side.minY) / side.height * n.height
    } else {
        y = p.y
    }
    y = min(max(y, n.minY + inset), n.maxY - inset)
    let target = CGPoint(x: right ? n.minX + 2 : n.maxX - 3, y: y)
    CGWarpMouseCursorPosition(target)
    CGAssociateMouseAndMouseCursorPosition(1)
    lastJump = CFAbsoluteTimeGetCurrent()
    if verbose { print(String(format: "  jump -> (%.0f,%.0f)", target.x, target.y)) }
}

let mask = CGEventMask(1 << CGEventType.mouseMoved.rawValue)
guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
    eventsOfInterest: mask,
    callback: { _, type, event, _ in
        if type == .mouseMoved { handle(event) }
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
else {
    print("cursor-cross: event tap refused (needs Accessibility or Input Monitoring permission)")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
print("cursor-cross: mode \(mode); displays \(displays())")
CFRunLoopRun()

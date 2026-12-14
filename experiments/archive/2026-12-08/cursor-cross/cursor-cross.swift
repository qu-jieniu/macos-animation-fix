// cursor-cross: natural cursor movement between side-by-side displays of different sizes.
//
// macOS crosses between side-by-side displays at the same point height and only where their edges
// overlap. With a taller, denser neighbour (the portrait Dell next to the TV) that lands the cursor
// at the wrong physical height and leaves walls at the top and bottom. A listen-only Quartz event
// tap sees every mouse movement, including pushes against an edge that no longer move the cursor:
//   - after macOS moves the cursor across a shared vertical edge, it is moved to the mapped height;
//   - a push against an edge outside the neighbour's height moves the cursor across.
// Height mapping:
//   physical      same physical height: the main display's mid-height (where `displays-align` lines
//                 the screens up) stays fixed, other heights scale by the displays' vertical
//                 densities (points per cm from CGDisplayScreenSize)
//   proportional  top maps to top, bottom to bottom
//   straight      same point height (macOS behaviour, plus no walls)
// The landing point stays a few points inside the display so an auto-hidden Dock or menu bar isn't
// triggered. Geometry is read on every event (Quartz global coordinates, y down).
// Usage: cursor-cross [physical|proportional|straight] [--verbose]
import CoreGraphics
import Foundation

let args = CommandLine.arguments.dropFirst()
let mode = args.first(where: { ["physical", "proportional", "straight"].contains($0) }) ?? "physical"
let verbose = args.contains("--verbose")
setvbuf(stdout, nil, _IOLBF, 0)

let inset: CGFloat = 6

struct Display: Equatable {
    let id: CGDirectDisplayID
    let frame: CGRect
    let ptPerMM: CGFloat  // vertical density
    func contains(_ p: CGPoint) -> Bool {
        p.x >= frame.minX && p.x < frame.maxX && p.y >= frame.minY && p.y < frame.maxY
    }
}

func displays() -> [Display] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &count)
    return ids.prefix(Int(count)).map { id in
        let frame = CGDisplayBounds(id)
        let mm = CGDisplayScreenSize(id).height
        return Display(id: id, frame: frame, ptPerMM: mm > 0 ? frame.height / mm : 0)
    }
}

/// Display sharing the given display's right (or left) edge.
func neighbour(of d: Display, right: Bool, in all: [Display]) -> Display? {
    let edge = right ? d.frame.maxX : d.frame.minX
    return all.first { $0 != d && abs((right ? $0.frame.minX : $0.frame.maxX) - edge) < 1 }
}

func mapY(_ y: CGFloat, from a: Display, to b: Display) -> CGFloat {
    var out = y
    switch mode {
    case "proportional":
        out = b.frame.minY + (y - a.frame.minY) / a.frame.height * b.frame.height
    case "physical" where a.ptPerMM > 0 && b.ptPerMM > 0:
        let anchor = CGDisplayBounds(CGMainDisplayID()).midY
        out = anchor + (y - anchor) / a.ptPerMM * b.ptPerMM
    default:
        break
    }
    return min(max(out, b.frame.minY + inset), b.frame.maxY - inset)
}

func warp(_ p: CGPoint) {
    CGWarpMouseCursorPosition(p)
    // Re-associate so the warp doesn't freeze the cursor for the default suppression interval.
    CGAssociateMouseAndMouseCursorPosition(1)
}

var previous: (display: Display, point: CGPoint)?

func handle(_ event: CGEvent) {
    var p = event.location
    let dx = CGFloat(event.getIntegerValueField(.mouseEventDeltaX))
    let all = displays()
    guard let here = all.first(where: { $0.contains(p) }) else { previous = nil; return }
    var current = here
    defer { previous = (current, p) }

    // macOS just carried the cursor across a shared vertical edge: correct the height.
    if let prev = previous, prev.display != here,
       neighbour(of: prev.display, right: here.frame.minX >= prev.display.frame.maxX - 1, in: all) == here {
        let y = mapY(p.y, from: prev.display, to: here)
        if abs(y - p.y) >= 1 {
            if verbose { print(String(format: "cross -> (%.0f,%.0f) corrected to y=%.0f", p.x, p.y, y)) }
            p = CGPoint(x: p.x, y: y)
            warp(p)
        }
        return
    }

    // A push into an edge where macOS has no neighbour at this height: move across.
    let f = here.frame
    let right = dx > 0 && p.x >= f.maxX - 1.5
    let left = dx < 0 && p.x <= f.minX + 0.5
    guard right || left, let next = neighbour(of: here, right: right, in: all) else { return }
    if p.y >= next.frame.minY && p.y < next.frame.maxY { return }  // macOS crosses here itself
    let target = CGPoint(x: right ? next.frame.minX + 2 : next.frame.maxX - 3, y: mapY(p.y, from: here, to: next))
    if verbose { print(String(format: "push at (%.0f,%.0f) -> (%.0f,%.0f)", p.x, p.y, target.x, target.y)) }
    warp(target)
    // Record the landing display so the next event isn't treated as a macOS crossing.
    current = next
    p = target
}

var tap: CFMachPort?
let mask = CGEventMask(1 << CGEventType.mouseMoved.rawValue)
tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
    eventsOfInterest: mask,
    callback: { _, type, event, _ in
        switch type {
        case .mouseMoved: handle(event)
        // macOS disables a tap that stalls or when input is secured; turn it straight back on.
        case .tapDisabledByTimeout, .tapDisabledByUserInput: if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        default: break
        }
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
guard let eventTap = tap else {
    print("cursor-cross: event tap refused (grant Accessibility in Privacy & Security)")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, eventTap, 0), .commonModes)
CGEvent.tapEnable(tap: eventTap, enable: true)
let summary = displays().map { "\($0.frame) \(String(format: "%.2f", $0.ptPerMM)) pt/mm" }
print("cursor-cross: mode \(mode); \(summary.joined(separator: "; "))")
CFRunLoopRun()

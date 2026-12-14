// Probe native crossing: put the cursor on the Dell's right edge at several heights, post a
// rightward mouse move, and report which display the cursor ends up on.
import AppKit
import CoreGraphics

func where_() -> CGPoint { CGEvent(source: nil)!.location }
let src = CGEventSource(stateID: .hidSystemState)
let start = where_()
for y in stride(from: -40.0, through: 1860.0, by: 100.0) {
    let edge = CGPoint(x: -2, y: y)
    CGWarpMouseCursorPosition(edge)
    CGAssociateMouseAndMouseCursorPosition(1)
    usleep(60_000)
    var p = where_()
    for _ in 0..<6 {
        let next = CGPoint(x: p.x + 4, y: p.y)
        if let e = CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: next, mouseButton: .left) {
            e.setIntegerValueField(.mouseEventDeltaX, value: 4)
            e.setIntegerValueField(.mouseEventDeltaY, value: 0)
            e.post(tap: .cghidEventTap)
        }
        usleep(30_000)
        p = where_()
    }
    print(String(format: "quartz y=%6.0f -> cursor (%.1f, %.1f) %@", y, p.x, p.y, p.x >= 0 ? "TV" : "Dell (blocked)"))
}
CGWarpMouseCursorPosition(start)
CGAssociateMouseAndMouseCursorPosition(1)

// Synthetic push test: start on the Dell at a given height and post relative rightward moves.
// Reports the cursor position after each move so we can see where (and whether) it stops.
import CoreGraphics
import Foundation

func loc() -> CGPoint { CGEvent(source: nil)!.location }
let src = CGEventSource(stateID: .hidSystemState)
let heights = CommandLine.arguments.dropFirst().compactMap { Double($0) }
let saved = loc()
for y in heights {
    CGWarpMouseCursorPosition(CGPoint(x: -60, y: y))
    CGAssociateMouseAndMouseCursorPosition(1)
    usleep(150_000)
    var trail: [String] = []
    for _ in 0..<25 {
        let p = loc()
        guard let e = CGEvent(mouseEventSource: src, mouseType: .mouseMoved,
                              mouseCursorPosition: CGPoint(x: p.x + 5, y: p.y), mouseButton: .left) else { break }
        e.setIntegerValueField(.mouseEventDeltaX, value: 5)
        e.setIntegerValueField(.mouseEventDeltaY, value: 0)
        e.post(tap: .cghidEventTap)
        usleep(25_000)
        trail.append(String(format: "%.0f", loc().x))
    }
    let end = loc()
    print(String(format: "start y=%5.0f  end (%.1f, %.1f) %@   x trail: %@", y, end.x, end.y,
                 end.x >= 0 ? "on TV" : "stuck on Dell", trail.joined(separator: " ")))
}
CGWarpMouseCursorPosition(saved)
CGAssociateMouseAndMouseCursorPosition(1)

import AppKit
import ApplicationServices
import ApplicationServices.AXUIElement
import ApplicationServices.AXAttributeNames

// Depth and element count of the accessibility tree for each on-screen app window.
let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
print("trusted=\(AXIsProcessTrusted())")
var results: [(name: String, depth: Int, count: Int, maxChildren: Int)] = []
func walk(_ e: AXUIElement, _ depth: Int, _ limit: Int, _ acc: inout (count: Int, maxChildren: Int, maxDepth: Int)) {
    if acc.count > limit { return }
    acc.count += 1
    acc.maxDepth = max(acc.maxDepth, depth)
    var value: AnyObject?
    guard AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &value) == .success,
          let children = value as? [AXUIElement] else { return }
    acc.maxChildren = max(acc.maxChildren, children.count)
    for c in children { walk(c, depth + 1, limit, &acc) }
}
for app in apps {
    let e = AXUIElementCreateApplicationPid(app.processIdentifier)
    var value: AnyObject?
    guard AXUIElementCopyAttributeValue(e, kAXWindowsAttribute as CFString, &value) == .success,
          let windows = value as? [AXUIElement], !windows.isEmpty else { continue }
    var acc = (count: 0, maxChildren: 0, maxDepth: 0)
    var visible = 0
    for w in windows {
        var sub: AnyObject?
        var main: AnyObject?
        AXUIElementCopyAttributeValue(w, kAXSubroleAttribute as CFString, &sub)
        _ = main
        var pos: AnyObject?, size: AnyObject?
        if AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &pos) == .success,
           AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &size) == .success { visible += 1 }
        walk(w, 1, 6000, &acc)
    }
    let name = app.localizedName ?? "?"
    results.append((name, acc.maxDepth, acc.count, acc.maxChildren))
    _ = visible
}
print("--- accessibility tree depth / size per app (capped at 6000 elements) ---")
for r in results.sorted(by: { $0.depth > $1.depth }).prefix(16) {
    print("depth=\(r.depth) elements=\(r.count) widestRow=\(r.maxChildren) app=\(r.name)")
}

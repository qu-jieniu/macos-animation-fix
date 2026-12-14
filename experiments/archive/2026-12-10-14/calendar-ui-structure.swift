import AppKit
import ApplicationServices

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}
func text(_ element: AXUIElement, _ name: String) -> String {
    attribute(element, name) as? String ?? ""
}
let app = AXUIElementCreateApplication(670)
AXUIElementSetMessagingTimeout(app, 1)
print("trusted=\(AXIsProcessTrusted()) frontmost=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "unknown")")
let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
print("calendarWindows=\(windows.count)")
var roles: [String: Int] = [:]
var pending = windows.enumerated().map { ($0.element, "w\($0.offset)", 0) }
var visited = 0
while let (element, path, depth) = pending.popLast(), visited < 4000 {
    visited += 1
    let role = text(element, kAXRoleAttribute)
    roles[role, default: 0] += 1
    var names: CFArray?
    AXUIElementCopyActionNames(element, &names)
    let actions = names as? [String] ?? []
    let selected = attribute(element, kAXSelectedChildrenAttribute) as? [AXUIElement] ?? []
    if !actions.isEmpty || role == "AXList" || text(element, kAXRoleDescriptionAttribute).localizedCaseInsensitiveContains("event") || !selected.isEmpty || depth == 0 {
        print("path=\(path) role=\(role) subrole=\(text(element, kAXSubroleAttribute)) roleDescription=\(text(element, kAXRoleDescriptionAttribute)) selected=\(selected.count) actions=\(actions)")
    }
    if depth >= 30 { continue }
    let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    for (i, child) in children.enumerated().reversed() { pending.append((child, path + ".\(i)", depth + 1)) }
}
print("visited=\(visited) roleCounts=\(roles)")

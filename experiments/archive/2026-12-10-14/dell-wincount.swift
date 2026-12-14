import CoreGraphics
import Foundation

// All windows (on-screen and off-screen), grouped by owning process.
guard let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { exit(1) }
var rows: [String: (count: Int, onscreen: Int, layers: Set<Int>, area: Double)] = [:]
var totalOn = 0
for w in all {
    let owner = w[kCGWindowOwnerName as String] as? String ?? "?"
    let layer = w[kCGWindowLayer as String] as? Int ?? 0
    let on = w[kCGWindowIsOnscreen as String] as? Bool ?? false
    var area = 0.0
    if let d = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: d) { area = r.width * r.height }
    var v = rows[owner] ?? (0, 0, [], 0)
    v.count += 1; v.onscreen += on ? 1 : 0; v.layers.insert(layer); v.area += area
    rows[owner] = v
    totalOn += on ? 1 : 0
}
print("totalWindows=\(all.count) onscreen=\(totalOn)")
print("--- owners by total window count ---")
for (owner, v) in rows.sorted(by: { $0.value.count > $1.value.count }).prefix(22) {
    print("\(v.count) onscreen=\(v.onscreen) areaMP=\(String(format: "%.1f", v.area / 1e6)) layers=\(v.layers.sorted().prefix(6)) owner=\(owner)")
}

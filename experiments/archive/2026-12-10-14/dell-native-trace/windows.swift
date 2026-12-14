import CoreGraphics
import Foundation

let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
    print("window enumeration failed")
    exit(1)
}
var areas: [(owner: String, name: String, layer: Int, width: Double, height: Double, area: Double, alpha: Double, x: Double, y: Double)] = []
for window in windows {
    let owner = window[kCGWindowOwnerName as String] as? String ?? "?"
    let name = window[kCGWindowName as String] as? String ?? ""
    let layer = window[kCGWindowLayer as String] as? Int ?? 0
    let alpha = window[kCGWindowAlpha as String] as? Double ?? 0
    guard let boundsDictionary = window[kCGWindowBounds as String] as? NSDictionary,
          let bounds = CGRect(dictionaryRepresentation: boundsDictionary) else { continue }
    let area = bounds.width * bounds.height
    areas.append((owner, name, layer, bounds.width, bounds.height, area, alpha, bounds.minX, bounds.minY))
}
print("onscreen windows=\(windows.count)")
for window in areas.sorted(by: { $0.area > $1.area }).prefix(30) {
    print("owner=\(window.owner) name=\(window.name.prefix(70)) layer=\(window.layer) size=\(window.width)x\(window.height) origin=\(window.x),\(window.y) megapixels=\(window.area / 1_000_000) alpha=\(window.alpha)")
}
let counts = Dictionary(grouping: areas, by: \.owner).mapValues(\.count)
print("--- onscreen counts ---")
for (owner, count) in counts.sorted(by: { $0.value > $1.value }) {
    print("\(owner)=\(count)")
}

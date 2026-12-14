import CoreGraphics
import Foundation

func inventory(_ label: String, _ list: (UnsafeMutablePointer<UInt32>, UInt32, inout UInt32) -> CGError) {
    var count: UInt32 = 0
    var ids = [CGDirectDisplayID](repeating: 0, count: 32)
    let error = list(&ids, UInt32(ids.capacity), &count)
    guard error == .success else {
        print("\(label) error=\(error.rawValue)")
        return
    }
    for id in ids.prefix(Int(count)) {
        let mode = CGDisplayCopyDisplayMode(id)
        let flags = mode.map { String($0.ioFlags, radix: 16) } ?? "none"
        let modeDescription = mode.map { "\($0.width)x\($0.height) backing=\($0.pixelWidth)x\($0.pixelHeight) hz=\($0.refreshRate)" } ?? "none"
        print("\(label) id=\(id) vendor=\(CGDisplayVendorNumber(id)) model=\(CGDisplayModelNumber(id)) serial=\(CGDisplaySerialNumber(id)) active=\(CGDisplayIsActive(id)) online=\(CGDisplayIsOnline(id)) builtin=\(CGDisplayIsBuiltin(id)) main=\(CGDisplayIsMain(id)) rotation=\(CGDisplayRotation(id)) bounds=\(NSStringFromRect(CGDisplayBounds(id))) mode=\(modeDescription) flags=\(flags)")
    }
}

inventory("ONLINE", { ids, capacity, count in CGGetOnlineDisplayList(capacity, ids, &count) })
inventory("ACTIVE", { ids, capacity, count in CGGetActiveDisplayList(capacity, ids, &count) })

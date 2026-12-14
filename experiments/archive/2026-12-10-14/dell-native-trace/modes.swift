import AppKit
import CoreGraphics

for screen in NSScreen.screens {
    let name = screen.localizedName
    guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
    let id = number.uint32Value
    guard let mode = CGDisplayCopyDisplayMode(id) else { continue }
    print("DISPLAY name=\(name) id=\(id) logical=\(mode.width)x\(mode.height) backing=\(mode.pixelWidth)x\(mode.pixelHeight) hz=\(mode.refreshRate) flags=\(String(mode.ioFlags, radix: 16)) usable=\(mode.isUsableForDesktopGUI()) bounds=\(CGDisplayBounds(id))")
    let all = CGDisplayCopyAllDisplayModes(id, nil) as? [CGDisplayMode] ?? []
    for item in all {
        let w = item.width, h = item.height
        let pw = item.pixelWidth, ph = item.pixelHeight
        let hz = item.refreshRate
        if (w == 1080 && h == 1920) || (w == 1920 && h == 1080) || (w == 3008 && h == 1692) || (w == 3360 && h == 1890) {
            print("MODE logical=\(w)x\(h) backing=\(pw)x\(ph) hz=\(hz) flags=\(String(item.ioFlags, radix: 16)) usable=\(item.isUsableForDesktopGUI())")
        }
    }
}

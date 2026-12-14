cat > /tmp/rotate.swift <<'EOF'
import CoreGraphics
import Foundation

// args: <rotation 0|90|180|270> <displayID-as-uint32>
let rot = UInt32(CommandLine.arguments[1])!
let did = UInt32(CommandLine.arguments[2])!

var err: CGError = .success
// modeID 0 = "current mode", rotation applied by CGConfigureDisplayWithDisplayMode
let cfg = CGBeginDisplayConfiguration(&err)
let n = CGDisplayModeGetHeight  // placeholder to keep symbol; not used
_ = n
let mode = CGDisplayCopyDisplayMode(did)
let w = CGDisplayModeGetWidth(mode)
let h = CGDisplayModeGetHeight(mode)
let rr = CGDisplayModeGetRefreshRate(mode)
print("display \(did) mode \(w)x\(h)@\(rr), setting rotation \(rot)")

CGConfigureDisplayWithDisplayMode(cfg, did, mode, [
    kCGDisplayBeginConfigurationFlag,
] as CFDictionary as! [String: Any] as CFDictionary)
_ = CGCompleteDisplayConfiguration(cfg, .permanently)

// Rotation is applied via the mode option dictionary, so re-apply with rotation option:
let cfg2 = CGBeginDisplayConfiguration(&err)
let opts: [CFString: Any] = [kCGDisplayOptionRotation: rot]
// mode options require re-fetching mode; use kCGDisplayOptionRotation
let mode2 = CGDisplayCopyDisplayMode(did)
let modeDict: [String: Any] = [:]
_ = modeDict
// Use private SkyLight fallback via dlsym
typealias Fn = @convention(c) (UInt32, Float, UInt32) -> Int32
if let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) {
    if let sym = dlsym(h, "SLSSetDisplayRotation") {
        let fn = unsafeBitCast(sym, to: Fn.self)
        let r = fn(did, Float(rot), 0)
        print("SLSSetDisplayRotation returned \(r)")
    }
}
_ = CGCompleteDisplayConfiguration(cfg2, .permanently)
EOF
echo "wrote /tmp/rotate.swift"; swiftc -o /tmp/rotate /tmp/rotate.swift 2>&1 | head -20 && echo "compiled" || echo "compile failed"
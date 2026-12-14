cat > /tmp/rotate.swift <<'EOF'
import Foundation
import CoreGraphics
import Darwin

// SLSSetDisplayRotation(CGDirectDisplayID, float degrees, uint32 flags) -> int32
typealias SLSRotate = @convention(c) (UInt32, Float, UInt32) -> Int32

let rot = Float(CommandLine.arguments[1]) ?? 0

guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) else {
    print("dlopen failed"); exit(1)
}
guard let sym = dlsym(h, "SLSSetDisplayRotation") else {
    print("symbol missing"); exit(1)
}
let fn = unsafeBitCast(sym, to: SLSRotate.self)

// find the Dell display ID by matching CGDisplayIsActive and its name
var did: CGDirectDisplayID = 0
var count: UInt32 = 0
CGGetActiveDisplayList(0, nil, &count)
var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
CGGetActiveDisplayList(count, &ids, &count)
for id in ids {
    let w = CGDisplayPixelsWide(id)
    let h = CGDisplayPixelsHigh(id)
    // Dell: 3840x2160 physical, portrait-rotated
    let name = "\(w)x\(h)"
    print("display \(id): \(name)")
    if w == 3840 && h == 2160 { did = id }
}
if did == 0 {
    print("Dell 3840x2160 not found"); exit(1)
}
print("setting display \(did) rotation to \(rot)")
let r = fn(did, rot, 0)
print("SLSSetDisplayRotation returned \(r)")
EOF
swiftc -o /tmp/rotate /tmp/rotate.swift 2>&1 | head -20 && echo COMPILED_OK
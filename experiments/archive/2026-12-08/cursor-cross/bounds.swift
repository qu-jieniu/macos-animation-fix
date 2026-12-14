import CoreGraphics
var ids = [CGDirectDisplayID](repeating: 0, count: 8); var n: UInt32 = 0
CGGetActiveDisplayList(8, &ids, &n)
for id in ids.prefix(Int(n)) { print(id, CGDisplayBounds(id), "main:", CGDisplayIsMain(id) != 0) }

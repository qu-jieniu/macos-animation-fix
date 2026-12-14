import CoreGraphics
var ids = [CGDirectDisplayID](repeating: 0, count: 8); var n: UInt32 = 0
CGGetActiveDisplayList(8, &ids, &n)
for id in ids.prefix(Int(n)) {
  let b = CGDisplayBounds(id), mm = CGDisplayScreenSize(id), rot = CGDisplayRotation(id)
  print(id, "bounds", b, "size mm", mm, "rotation", rot, String(format: "pt/cm w=%.2f h=%.2f", b.width / (mm.width/10), b.height / (mm.height/10)))
}

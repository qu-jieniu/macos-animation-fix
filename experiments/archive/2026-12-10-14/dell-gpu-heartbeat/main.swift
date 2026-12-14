import Foundation
import Metal
import Darwin

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard let device = MTLCreateSystemDefaultDevice(),
      let queue = device.makeCommandQueue(),
      let scratch = device.makeBuffer(length: 4 * 1024 * 1024, options: .storageModePrivate) else {
    fail("Unable to initialize the GPU diagnostic")
}

func pulse(_ value: UInt8) -> Bool {
    autoreleasepool {
        guard let command = queue.makeCommandBuffer(),
              let encoder = command.makeBlitCommandEncoder() else { return false }
        encoder.fill(buffer: scratch, range: 0..<scratch.length, value: value)
        encoder.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        return command.status == .completed
    }
}

guard pulse(0) else { fail("Initial GPU command failed") }
print("GPU heartbeat active: 60 seconds, 4 MiB scratch buffer, no recording")
fflush(stdout)
let start = DispatchTime.now().uptimeNanoseconds
let duration: UInt64 = 60_000_000_000
var value: UInt8 = 1
while DispatchTime.now().uptimeNanoseconds - start < duration {
    usleep(16_667)
    guard pulse(value) else { fail("GPU command failed; diagnostic stopped") }
    value &+= 1
}
print("GPU heartbeat finished")

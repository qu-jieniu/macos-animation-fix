import CoreGraphics
import CoreVideo
import Foundation

print("screenCapturePreflight=\(CGPreflightScreenCaptureAccess())")
var samples: [UInt64] = []
var scales: [Int32] = []
let callback: CVDisplayLinkOutputCallback = { _, _, output, _, _, _ in
    scales.append(output.pointee.videoTimeScale)
    return kCVReturnSuccess
}
for displayID: CGDirectDisplayID in [1, 2] {
    var link: CVDisplayLink?
    let create = CVDisplayLinkCreateWithCGDisplay(displayID, &link)
    guard create == kCVReturnSuccess, let link else {
        print("display=\(displayID) createError=\(create)")
        continue
    }
    let expected = 1.0 / CVDisplayLinkGetActualOutputVideoRefreshPeriod(link)
    samples = []
    scales = []
    let set = CVDisplayLinkSetOutputCallback(link, callback, nil)
    guard set == kCVReturnSuccess else {
        print("display=\(displayID) callbackError=\(set)")
        continue
    }
    let start = CVDisplayLinkStart(link)
    guard start == kCVReturnSuccess else {
        print("display=\(displayID) startError=\(start)")
        continue
    }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 5))
    CVDisplayLinkStop(link)
    let times = zip(samples, scales).map { Double($0) / Double($1) }
    let deltas = zip(times, times.dropFirst()).map { $1 - $0 }
    let sorted = deltas.sorted()
    let median = sorted.isEmpty ? 0 : sorted[sorted.count / 2]
    let maximum = sorted.last ?? 0
    let minimum = sorted.first ?? 0
    let late = deltas.filter { $0 > expected * 1.5 }.count
    print("display=\(displayID) callbacks=\(times.count) expectedHz=\(expected) measuredHz=\(median == 0 ? 0 : 1 / median) minMs=\(minimum * 1000) medianMs=\(median * 1000) maxMs=\(maximum * 1000) intervalsOver150percent=\(late)")
}

import CoreGraphics
import Foundation
let before = CGPreflightScreenCaptureAccess()
print("preflight_before=\(before)")
let requested = CGRequestScreenCaptureAccess()
print("request_result=\(requested)")
print("preflight_after=\(CGPreflightScreenCaptureAccess())")

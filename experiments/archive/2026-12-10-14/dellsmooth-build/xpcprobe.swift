import Foundation
import AppKit

@objc(XPCProbeProtocol)
public protocol XPCProbeProtocol {
    func ping(_ reply: @escaping (String) -> Void)
}

final class Probe: NSObject, XPCProbeProtocol {
    func ping(_ reply: @escaping (String) -> Void) {
        print("PROBE_PING")
        fflush(stdout)
        reply("pong")
    }
}

final class Delegate: NSObject, NSXPCListenerDelegate {
    let probe = Probe()
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        print("PROBE_ACCEPT")
        fflush(stdout)
        connection.exportedInterface = NSXPCInterface(with: XPCProbeProtocol.self)
        connection.exportedObject = probe
        connection.resume()
        return true
    }
}

let args = CommandLine.arguments
if args.count > 1 && args[1] == "server" {
    let delegate = Delegate()
    let listener = NSXPCListener(machServiceName: "local.jieniu.DellSmooth.probe")
    listener.delegate = delegate
    listener.resume()
    print("PROBE_READY")
    fflush(stdout)
    NSApplication.shared.run()
} else {
    let connection = NSXPCConnection(machServiceName: "local.jieniu.DellSmooth.probe", options: [])
    connection.remoteObjectInterface = NSXPCInterface(with: XPCProbeProtocol.self)
    connection.invalidationHandler = { print("PROBE_INVALIDATED") }
    connection.resume()
    let proxy = connection.remoteObjectProxyWithErrorHandler { print("PROBE_ERROR \($0)") } as? XPCProbeProtocol
    let semaphore = DispatchSemaphore(value: 0)
    proxy?.ping { print("PROBE_REPLY \($0)"); semaphore.signal() }
    if semaphore.wait(timeout: .now() + 5) == .timedOut { print("PROBE_TIMEOUT") }
    connection.invalidate()
}

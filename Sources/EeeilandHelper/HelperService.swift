import Foundation
import os
import EeeilandShared

final class HelperService: NSObject, NowPlayingHelperProtocol, NSXPCListenerDelegate {
    private let log = Logger(subsystem: "com.eeeiland.app", category: "HelperService")
    private let bridge = MediaRemoteBridge()
    private let lock = NSLock()
    private var connection: NSXPCConnection?

    private var client: NowPlayingClientProtocol? {
        lock.lock(); defer { lock.unlock() }
        return connection?.remoteObjectProxyWithErrorHandler { [log] error in
            log.error("push failed: \(error.localizedDescription, privacy: .public)")
        } as? NowPlayingClientProtocol
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        // The newest connection wins (e.g. the app toggled Now Playing off and on quickly): stop
        // the bridge for the old client and drop it. The bridge queue is serial, so the new
        // client's start() runs after this stop.
        if let old = connection {
            log.notice("replacing previous connection")
            bridge.stop()
            connection = nil
            old.invalidate()
        }
        newConnection.exportedInterface = NowPlayingXPC.helperInterface()
        newConnection.exportedObject = self
        newConnection.remoteObjectInterface = NowPlayingXPC.clientInterface()
        let drop: () -> Void = { [weak self, weak newConnection] in
            guard let self else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            // A replaced connection's handler must not stop the bridge for its successor.
            guard self.connection === newConnection else { return }
            self.connection = nil
            self.bridge.stop()
        }
        newConnection.invalidationHandler = drop
        newConnection.interruptionHandler = drop
        connection = newConnection
        newConnection.resume()
        return true
    }

    /// Runs `body` only when the in-flight XPC message came from the current connection, so a late
    /// call from a replaced connection (e.g. its stop() arriving after the new client's start()) is
    /// ignored. Bridge calls only enqueue onto its serial queue, so holding the lock is cheap and
    /// keeps the check and the enqueue ordered against connection replacement.
    private func ifFromCurrentConnection(_ body: () -> Void) {
        lock.lock(); defer { lock.unlock() }
        guard NSXPCConnection.current() === connection else { return }
        body()
    }

    func start() {
        ifFromCurrentConnection {
            bridge.start { [weak self] info in
                self?.client?.nowPlayingChanged(info?.dictionary)
            }
        }
    }

    func stop() {
        ifFromCurrentConnection { bridge.stop() }
    }
    func send(command: Int) { bridge.send(command: command) }
    func seek(to seconds: Double) { bridge.seek(to: seconds) }
}

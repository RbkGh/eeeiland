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
        guard connection == nil else {
            log.error("rejecting second connection")
            return false
        }
        newConnection.exportedInterface = NowPlayingXPC.helperInterface()
        newConnection.exportedObject = self
        newConnection.remoteObjectInterface = NowPlayingXPC.clientInterface()
        let drop: () -> Void = { [weak self, weak newConnection] in
            guard let self else { return }
            self.lock.lock()
            if self.connection === newConnection { self.connection = nil }
            self.lock.unlock()
            self.bridge.stop()
        }
        newConnection.invalidationHandler = drop
        newConnection.interruptionHandler = drop
        connection = newConnection
        newConnection.resume()
        return true
    }

    func start() {
        bridge.start { [weak self] info in
            self?.client?.nowPlayingChanged(info?.dictionary)
        }
    }

    func stop() { bridge.stop() }
    func send(command: Int) { bridge.send(command: command) }
    func seek(to seconds: Double) { bridge.seek(to: seconds) }
}

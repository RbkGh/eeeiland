import Foundation

public let nowPlayingServiceName = "com.apple.controlcenter.EeeilandHelper"

@objc public protocol NowPlayingHelperProtocol {
    func start()
    func stop()
    func send(command: Int)
    func seek(to seconds: Double)
}

@objc public protocol NowPlayingClientProtocol {
    func nowPlayingChanged(_ info: [String: Any]?)
}

public enum NowPlayingXPC {
    public static func helperInterface() -> NSXPCInterface {
        NSXPCInterface(with: NowPlayingHelperProtocol.self)
    }

    public static func clientInterface() -> NSXPCInterface {
        let interface = NSXPCInterface(with: NowPlayingClientProtocol.self)
        let classes = NSSet(array: [NSDictionary.self, NSString.self, NSNumber.self, NSData.self, NSNull.self])
        interface.setClasses(classes as! Set<AnyHashable>, for: #selector(NowPlayingClientProtocol.nowPlayingChanged(_:)),
                             argumentIndex: 0, ofReply: false)
        return interface
    }
}

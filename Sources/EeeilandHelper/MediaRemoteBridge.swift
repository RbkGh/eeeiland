import Foundation
import os
import EeeilandShared

/// Thin wrapper over the private MediaRemote framework, loaded with dlopen/dlsym.
/// All MediaRemote callbacks and every `onChange` call run on one serial queue.
final class MediaRemoteBridge {
    private typealias InfoBlock = @convention(block) (CFDictionary?) -> Void
    private typealias BoolBlock = @convention(block) (Bool) -> Void
    private typealias ClientBlock = @convention(block) (AnyObject?) -> Void
    private typealias RegisterFn = @convention(c) (DispatchQueue) -> Void
    private typealias GetInfoFn = @convention(c) (DispatchQueue, @escaping InfoBlock) -> Void
    private typealias GetIsPlayingFn = @convention(c) (DispatchQueue, @escaping BoolBlock) -> Void
    private typealias GetClientFn = @convention(c) (DispatchQueue, @escaping ClientBlock) -> Void
    private typealias BundleIDFn = @convention(c) (AnyObject?) -> Unmanaged<CFString>?
    private typealias SendCommandFn = @convention(c) (UInt32, CFDictionary?) -> Bool
    private typealias SetElapsedFn = @convention(c) (Double) -> Void

    private struct Symbols {
        let register: RegisterFn
        let getInfo: GetInfoFn
        let getIsPlaying: GetIsPlayingFn
        let getClient: GetClientFn
        let bundleID: BundleIDFn
        let sendCommand: SendCommandFn
        let setElapsed: SetElapsedFn
    }

    private static let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
    private static let notificationNames = [
        "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        "kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
    ]

    private let log = Logger(subsystem: "com.eeeiland.app", category: "MediaRemoteBridge")
    private let queue = DispatchQueue(label: "com.eeeiland.helper.mediaremote")
    private let symbols: Symbols?
    private var observers: [NSObjectProtocol] = []
    private var onChange: ((NowPlayingInfo?) -> Void)?

    init() {
        symbols = Self.load(log)
    }

    private static func load(_ log: Logger) -> Symbols? {
        guard let handle = dlopen(path, RTLD_LAZY) else {
            log.error("MediaRemote could not be loaded")
            return nil
        }
        func sym<T>(_ name: String, as _: T.Type) -> T? {
            guard let p = dlsym(handle, name) else {
                log.error("MediaRemote symbol missing: \(name, privacy: .public)")
                return nil
            }
            return unsafeBitCast(p, to: T.self)
        }
        guard let register = sym("MRMediaRemoteRegisterForNowPlayingNotifications", as: RegisterFn.self),
              let getInfo = sym("MRMediaRemoteGetNowPlayingInfo", as: GetInfoFn.self),
              let getIsPlaying = sym("MRMediaRemoteGetNowPlayingApplicationIsPlaying", as: GetIsPlayingFn.self),
              let getClient = sym("MRMediaRemoteGetNowPlayingClient", as: GetClientFn.self),
              let bundleID = sym("MRNowPlayingClientGetBundleIdentifier", as: BundleIDFn.self),
              let sendCommand = sym("MRMediaRemoteSendCommand", as: SendCommandFn.self),
              let setElapsed = sym("MRMediaRemoteSetElapsedTime", as: SetElapsedFn.self)
        else { return nil }
        return Symbols(register: register, getInfo: getInfo, getIsPlaying: getIsPlaying, getClient: getClient,
                       bundleID: bundleID, sendCommand: sendCommand, setElapsed: setElapsed)
    }

    /// Registers for notifications and pushes the current state immediately (nil if unavailable).
    func start(onChange: @escaping (NowPlayingInfo?) -> Void) {
        queue.async { [self] in
            self.onChange = onChange
            guard let symbols else {
                onChange(nil)
                return
            }
            symbols.register(queue)
            if observers.isEmpty {
                observers = Self.notificationNames.map { name in
                    NotificationCenter.default.addObserver(forName: Notification.Name(name), object: nil, queue: nil) { [weak self] _ in
                        self?.queue.async { self?.refresh() }
                    }
                }
            }
            refresh()
        }
    }

    func stop() {
        queue.async { [self] in
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            observers = []
            onChange = nil
        }
    }

    func send(command: Int) {
        guard let symbols, command >= 0 else { return }
        _ = symbols.sendCommand(UInt32(command), nil)
    }

    func seek(to seconds: Double) {
        symbols?.setElapsed(seconds)
    }

    /// Fetches info, then isPlaying, then the client bundle ID, and pushes the result. Runs on `queue`.
    private func refresh() {
        guard let symbols else { return }
        symbols.getInfo(queue) { [self] cfInfo in
            let info = cfInfo as? [String: Any] ?? [:]
            symbols.getIsPlaying(queue) { [self] playing in
                symbols.getClient(queue) { [self] client in
                    let bundle = client.flatMap { symbols.bundleID($0)?.takeUnretainedValue() as String? }
                    onChange?(Self.makeInfo(info, isPlaying: playing, bundleID: bundle))
                }
            }
        }
    }

    private static func makeInfo(_ info: [String: Any], isPlaying: Bool, bundleID: String?) -> NowPlayingInfo? {
        func number(_ key: String) -> Double? { (info[key] as? NSNumber)?.doubleValue }
        var dict: [String: Any] = [
            "title": info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? "",
            "artist": info["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? "",
            "album": info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? "",
            "duration": number("kMRMediaRemoteNowPlayingInfoDuration") ?? 0,
            "elapsed": number("kMRMediaRemoteNowPlayingInfoElapsedTime") ?? 0,
            "timestamp": (info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date ?? Date()).timeIntervalSince1970,
            "rate": number("kMRMediaRemoteNowPlayingInfoPlaybackRate") ?? (isPlaying ? 1 : 0),
            "isPlaying": isPlaying,
        ]
        if let bundleID { dict["bundleID"] = bundleID }
        if let art = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data { dict["artwork"] = art }
        return NowPlayingInfo(dictionary: dict)
    }
}

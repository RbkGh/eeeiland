import Foundation
import CoreAudio
import os
import EeeilandCore

/// The default output device as shown by the volume HUD.
public struct AudioOutputDevice: Equatable {
    public var name: String
    public var transportType: UInt32
    public var kind: AudioOutputKind

    public init(name: String, transportType: UInt32) {
        self.name = name
        self.transportType = transportType
        self.kind = AudioOutputKind.classify(transport: transportType, name: name)
    }
}

public protocol AudioOutputControlling: AnyObject {
    var volume: Double? { get }
    /// Name and transport of the default output device.
    var defaultDevice: AudioOutputDevice? { get }
    var isMuted: Bool? { get }
    func setVolume(_ v: Double)
    func setMuted(_ m: Bool)
    var onChange: (() -> Void)? { get set }
}

public final class AudioOutput: AudioOutputControlling {
    // kAudioHardwareServiceDeviceProperty_VirtualMainVolume ('vmvc'): literal FourCC, since the
    // AudioToolbox constant is deprecated/unavailable to import.
    private static let virtualMainVolume: AudioObjectPropertySelector = 0x766D7663

    public var onChange: (() -> Void)?

    private let log = Logger(subsystem: "com.eeeiland.app", category: "AudioOutput")
    private var boundDevice: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var deviceListeners: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    private var defaultDeviceListener: AudioObjectPropertyListenerBlock?

    private static var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    public init() {
        bindDevice()
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            self.bindDevice()
            self.onChange?()
        }
        defaultDeviceListener = block
        var addr = Self.defaultDeviceAddress
        let status = AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, block)
        if status != noErr { log.error("default-device listener failed: \(status)") }
    }

    deinit {
        unbindDevice()
        if let block = defaultDeviceListener {
            var addr = Self.defaultDeviceAddress
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, block)
        }
    }

    // MARK: Device binding

    private func defaultDeviceID() -> AudioObjectID? {
        var addr = Self.defaultDeviceAddress
        var dev = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev)
        guard status == noErr, dev != AudioObjectID(kAudioObjectUnknown) else { return nil }
        return dev
    }

    private func unbindDevice() {
        for (var addr, block) in deviceListeners {
            AudioObjectRemovePropertyListenerBlock(boundDevice, &addr, .main, block)
        }
        deviceListeners = []
        boundDevice = AudioObjectID(kAudioObjectUnknown)
    }

    private func bindDevice() {
        unbindDevice()
        guard let dev = defaultDeviceID() else { return }
        boundDevice = dev
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.onChange?() }
        var addrs: [AudioObjectPropertyAddress] = [
            Self.address(Self.virtualMainVolume, element: kAudioObjectPropertyElementMain),
            Self.address(kAudioDevicePropertyMute, element: kAudioObjectPropertyElementMain),
            Self.address(kAudioDevicePropertyVolumeScalar, element: 1),
            Self.address(kAudioDevicePropertyVolumeScalar, element: 2),
        ]
        for i in addrs.indices {
            guard AudioObjectHasProperty(dev, &addrs[i]) else { continue }
            let status = AudioObjectAddPropertyListenerBlock(dev, &addrs[i], .main, block)
            if status == noErr {
                deviceListeners.append((addrs[i], block))
            } else {
                log.error("property listener failed: \(status)")
            }
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                element: AudioObjectPropertyElement) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
    }

    // MARK: Float / UInt32 helpers

    private func getFloat(_ dev: AudioObjectID, _ selector: AudioObjectPropertySelector,
                          element: AudioObjectPropertyElement) -> Float? {
        var addr = Self.address(selector, element: element)
        guard AudioObjectHasProperty(dev, &addr) else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private func setFloat(_ dev: AudioObjectID, _ selector: AudioObjectPropertySelector,
                          element: AudioObjectPropertyElement, _ v: Float) -> Bool {
        var addr = Self.address(selector, element: element)
        guard AudioObjectHasProperty(dev, &addr) else { return false }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(dev, &addr, &settable) == noErr, settable.boolValue else { return false }
        var value = v
        let status = AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        if status != noErr { log.error("set float property failed: \(status)") }
        return status == noErr
    }

    // MARK: AudioOutputControlling

    public var volume: Double? {
        guard let dev = defaultDeviceID() else { return nil }
        if let v = getFloat(dev, Self.virtualMainVolume, element: kAudioObjectPropertyElementMain) {
            return Double(v)
        }
        let channels = [1, 2].compactMap { getFloat(dev, kAudioDevicePropertyVolumeScalar, element: AudioObjectPropertyElement($0)) }
        guard !channels.isEmpty else { return nil }
        return Double(channels.reduce(0, +)) / Double(channels.count)
    }

    public func setVolume(_ v: Double) {
        guard let dev = defaultDeviceID() else { return }
        let value = Float(min(1, max(0, v)))
        if setFloat(dev, Self.virtualMainVolume, element: kAudioObjectPropertyElementMain, value) { return }
        for element in [1, 2] {
            _ = setFloat(dev, kAudioDevicePropertyVolumeScalar, element: AudioObjectPropertyElement(element), value)
        }
    }

    public var isMuted: Bool? {
        guard let dev = defaultDeviceID() else { return nil }
        var addr = Self.address(kAudioDevicePropertyMute, element: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(dev, &addr) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value != 0
    }

    public var defaultDevice: AudioOutputDevice? {
        guard let dev = defaultDeviceID() else { return nil }
        var transportAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType,
                                                       mScope: kAudioObjectPropertyScopeGlobal,
                                                       mElement: kAudioObjectPropertyElementMain)
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectGetPropertyData(dev, &transportAddr, 0, nil, &size, &transport) != noErr { transport = 0 }

        var nameAddr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName,
                                                  mScope: kAudioObjectPropertyScopeGlobal,
                                                  mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &name) { ptr in
            AudioObjectGetPropertyData(dev, &nameAddr, 0, nil, &nameSize, ptr)
        }
        let deviceName = status == noErr ? (name?.takeRetainedValue() as String?) ?? "" : ""
        return AudioOutputDevice(name: deviceName, transportType: transport)
    }

    /// System setting "Play feedback when volume is changed" (`com.apple.sound.beep.feedback`, global domain).
    /// Missing means off, which is the system default.
    public static var isSystemVolumeFeedbackEnabled: Bool {
        let key = "com.apple.sound.beep.feedback" as CFString
        if let value = CFPreferencesCopyAppValue(key, kCFPreferencesAnyApplication) as? NSNumber {
            return value.boolValue
        }
        if let value = UserDefaults(suiteName: "com.apple.sound.beep")?.object(forKey: key as String) as? NSNumber {
            return value.boolValue
        }
        return false
    }

    public func setMuted(_ m: Bool) {
        guard let dev = defaultDeviceID() else { return }
        var addr = Self.address(kAudioDevicePropertyMute, element: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(dev, &addr) else { return }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(dev, &addr, &settable) == noErr, settable.boolValue else { return }
        var value: UInt32 = m ? 1 : 0
        let status = AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        if status != noErr { log.error("set mute failed: \(status)") }
    }
}

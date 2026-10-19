import Foundation
import CoreAudio
import EeeilandCore
import os

public protocol AudioTapping: AnyObject {
    var buffer: SampleRingBuffer { get }
    /// Of the running aggregate device; 48_000 before start.
    var sampleRate: Double { get }
    var isRunning: Bool { get }
    /// nil after a successful start.
    var lastError: OSStatus? { get }
    /// noErr on success; idempotent. `start()` and `stop()` are main-thread only.
    @discardableResult func start() -> OSStatus
    /// Idempotent, tolerates partial setup.
    func stop()
}

/// Captures the global system mix (excluding this process) through a CoreAudio process tap
/// attached to a private aggregate device, downmixes it to mono and feeds `buffer`.
public final class AudioTap: AudioTapping {
    public let buffer: SampleRingBuffer
    public private(set) var sampleRate: Double = 48_000
    public private(set) var isRunning = false
    public private(set) var lastError: OSStatus?

    private let log = Logger(subsystem: "com.eeeiland.app", category: "AudioTap")
    private let ioQueue = DispatchQueue(label: "com.eeeiland.app.audiotap", qos: .userInteractive)

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var deviceStarted = false
    /// The IO block also holds the context strongly, so it outlives a failed stop/destroy.
    private var ioContext: IOContext?

    private var defaultDeviceListener: AudioObjectPropertyListenerBlock?

    private static var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    public init(bufferCapacity: Int = 8192) {
        buffer = SampleRingBuffer(capacity: bufferCapacity)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isRunning else { return }
            self.stop()
            self.start()
        }
        defaultDeviceListener = block
        var addr = Self.defaultDeviceAddress
        let status = AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, block)
        if status != noErr { log.error("default-device listener failed: \(status)") }
    }

    deinit {
        stop()
        if let block = defaultDeviceListener {
            var addr = Self.defaultDeviceAddress
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, block)
        }
    }

    // MARK: Start / stop

    @discardableResult
    public func start() -> OSStatus {
        if isRunning { return noErr }

        // 1. Own process object.
        guard let ownProcess = ownProcessObject() else {
            return fail("translate pid to process object", kAudioHardwareUnspecifiedError)
        }

        // 2. Process tap.
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [ownProcess])
        description.isPrivate = true
        description.muteBehavior = .unmuted
        description.uuid = UUID()
        var newTap = AudioObjectID(kAudioObjectUnknown)
        var status = AudioHardwareCreateProcessTap(description, &newTap)
        guard status == noErr, newTap != AudioObjectID(kAudioObjectUnknown) else {
            return fail("create process tap", status == noErr ? kAudioHardwareUnspecifiedError : status)
        }
        tapID = newTap

        // 3. Tap UID and default output device UID.
        guard let tapUID = readString(tapID, kAudioTapPropertyUID) else {
            return fail("read tap UID", kAudioHardwareUnspecifiedError)
        }
        guard let outputDevice = defaultOutputDevice(),
              let outputUID = readString(outputDevice, kAudioDevicePropertyDeviceUID) else {
            return fail("read default output device UID", kAudioHardwareUnspecifiedError)
        }

        // 4. Private aggregate device, tap-only: no sub-device list, so the input buffer list
        //    carries exactly the tap's channels and never a sub-device's mic input (a headset
        //    as default output would otherwise add its mic). Verified: the IO proc runs and the
        //    aggregate's input layout matches the tap format's mChannelsPerFrame. The main
        //    sub-device key stays to name the default output as the clock reference.
        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Eeeiland Tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: tapUID,
                                               kAudioSubTapDriftCompensationKey: true]],
            kAudioAggregateDeviceTapAutoStartKey: true,
        ]
        var newAggregate = AudioObjectID(kAudioObjectUnknown)
        status = AudioHardwareCreateAggregateDevice(composition as CFDictionary, &newAggregate)
        guard status == noErr, newAggregate != AudioObjectID(kAudioObjectUnknown) else {
            return fail("create aggregate device", status == noErr ? kAudioHardwareUnspecifiedError : status)
        }
        aggregateID = newAggregate

        // 5. Nominal sample rate.
        var rateAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var rate: Float64 = 0
        var rateSize = UInt32(MemoryLayout<Float64>.size)
        status = AudioObjectGetPropertyData(aggregateID, &rateAddr, 0, nil, &rateSize, &rate)
        guard status == noErr, rate > 0 else {
            return fail("read nominal sample rate", status == noErr ? kAudioHardwareUnspecifiedError : status)
        }
        sampleRate = rate

        // 6. IO proc on a private serial queue, then start.
        let context = IOContext(buffer: buffer)
        ioContext = context
        var newProc: AudioDeviceIOProcID?
        status = AudioDeviceCreateIOProcIDWithBlock(&newProc, aggregateID, ioQueue) {
            [context] _, inInputData, _, _, _ in
            context.process(inInputData)
        }
        guard status == noErr, let newProc else {
            return fail("create IO proc", status == noErr ? kAudioHardwareUnspecifiedError : status)
        }
        procID = newProc

        status = AudioDeviceStart(aggregateID, newProc)
        guard status == noErr else { return fail("start device", status) }
        deviceStarted = true

        isRunning = true
        lastError = nil
        return noErr
    }

    public func stop() {
        if deviceStarted, let procID {
            let status = AudioDeviceStop(aggregateID, procID)
            if status != noErr { log.error("stop device failed: \(status)") }
        }
        deviceStarted = false
        if let procID {
            let status = AudioDeviceDestroyIOProcID(aggregateID, procID)
            if status != noErr { log.error("destroy IO proc failed: \(status)") }
        }
        procID = nil
        ioContext = nil
        if aggregateID != AudioObjectID(kAudioObjectUnknown) {
            let status = AudioHardwareDestroyAggregateDevice(aggregateID)
            if status != noErr { log.error("destroy aggregate device failed: \(status)") }
        }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        if tapID != AudioObjectID(kAudioObjectUnknown) {
            let status = AudioHardwareDestroyProcessTap(tapID)
            if status != noErr { log.error("destroy process tap failed: \(status)") }
        }
        tapID = AudioObjectID(kAudioObjectUnknown)
        isRunning = false
    }

    /// Logs only when the status differs from the previous failure (or the previous start
    /// succeeded), so callers retrying a persistent failure don't flood the log.
    private func fail(_ step: StaticString, _ status: OSStatus) -> OSStatus {
        if status != lastError { log.error("\(step, privacy: .public) failed: \(status)") }
        lastError = status
        stop()
        return status
    }

    // MARK: Property helpers

    private func ownProcessObject() -> AudioObjectID? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var pid = getpid()
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr,
                                                UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object)
        guard status == noErr, object != AudioObjectID(kAudioObjectUnknown) else { return nil }
        return object
    }

    private func defaultOutputDevice() -> AudioObjectID? {
        var addr = Self.defaultDeviceAddress
        var dev = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev)
        guard status == noErr, dev != AudioObjectID(kAudioObjectUnknown) else { return nil }
        return dev
    }

    private func readString(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value)
        guard status == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }
}

/// State touched by the realtime IO block: the ring buffer and a preallocated scratch area.
/// `process` does not allocate, lock or log.
private final class IOContext {
    static let scratchFrames = 4096

    let buffer: SampleRingBuffer
    let scratch: UnsafeMutablePointer<Float>

    init(buffer: SampleRingBuffer) {
        self.buffer = buffer
        scratch = .allocate(capacity: Self.scratchFrames)
        scratch.initialize(repeating: 0, count: Self.scratchFrames)
    }

    deinit { scratch.deallocate() }

    /// Averages every channel of every buffer (interleaved or one buffer per channel) into
    /// mono Float32, in chunks of `scratchFrames`, and writes the result to the ring.
    func process(_ input: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        var totalChannels = 0
        var frames = Int.max
        for b in buffers {
            let channels = Int(b.mNumberChannels)
            guard channels > 0, b.mData != nil else { continue }
            totalChannels += channels
            frames = min(frames, Int(b.mDataByteSize) / (MemoryLayout<Float>.size * channels))
        }
        guard totalChannels > 0, frames > 0, frames != Int.max else { return }
        let gain = 1 / Float(totalChannels)

        var start = 0
        while start < frames {
            let count = min(Self.scratchFrames, frames - start)
            scratch.update(repeating: 0, count: count)
            for b in buffers {
                let channels = Int(b.mNumberChannels)
                guard channels > 0, let data = b.mData else { continue }
                let samples = data.assumingMemoryBound(to: Float.self)
                for f in 0..<count {
                    let base = (start + f) * channels
                    var sum: Float = 0
                    for c in 0..<channels { sum += samples[base + c] }
                    scratch[f] += sum
                }
            }
            for f in 0..<count { scratch[f] *= gain }
            buffer.write(UnsafeBufferPointer(start: scratch, count: count))
            start += count
        }
    }
}

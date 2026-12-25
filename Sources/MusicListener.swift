import CoreAudio
import Foundation
import os

/// Listens to the sound the Mac is playing. The audio is measured in memory and never saved or sent anywhere.
@available(macOS 14.2, *)
final class MusicListener {
    private let meter = OSAllocatedUnfairLock(initialState: MusicMeter())
    /// Setup runs here because macOS can hold it up while it asks for permission.
    private let setup = DispatchQueue(label: "music.setup")
    private let audio = DispatchQueue(label: "music.audio", qos: .userInteractive)

    // Used on `setup` only
    private var wanted = false
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private var outputListener: AudioObjectPropertyListenerBlock?

    var current: MusicMeter { meter.withLock { $0 } }

    func start() {
        setup.async { [self] in
            guard !wanted else { return }
            wanted = true
            open()
            // The sample rate can change along with the speakers or headphones, so start again.
            let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self, self.wanted else { return }
                self.close()
                self.open()
            }
            var address = Self.defaultOutput
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, setup, listener)
            outputListener = listener
        }
    }

    func stop() {
        setup.async { [self] in
            guard wanted else { return }
            wanted = false
            if let outputListener {
                var address = Self.defaultOutput
                AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, setup, outputListener)
            }
            outputListener = nil
            close()
        }
    }

    private static let defaultOutput = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    private func open() {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.name = "DS4 Dimmer"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        guard check(AudioHardwareCreateProcessTap(description, &tap), "create tap") else { return close() }

        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format), "read format"),
              format.mFormatID == kAudioFormatLinearPCM, format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32 else { return close() }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "DS4 Dimmer",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        guard check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device), "create device") else {
            return close()
        }

        let rate = format.mSampleRate
        let result = AudioDeviceCreateIOProcIDWithBlock(&callback, device, audio) { [meter] _, input, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let buffer = buffers.first, let data = buffer.mData else { return }
            let channels = max(1, Int(buffer.mNumberChannels))
            let all = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self),
                                          count: Int(buffer.mDataByteSize) / MemoryLayout<Float>.size)
            let mono = stride(from: 0, to: all.count - channels + 1, by: channels).map { frame in
                all[frame..<frame + channels].reduce(0, +) / Float(channels)
            }
            meter.withLock { $0.add(mono, sampleRate: rate) }
        }
        guard check(result, "create callback"), check(AudioDeviceStart(device, callback), "start") else { return close() }
    }

    private func close() {
        if device != kAudioObjectUnknown {
            if let callback {
                AudioDeviceStop(device, callback)
                AudioDeviceDestroyIOProcID(device, callback)
            }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        callback = nil
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
        meter.withLock { $0 = MusicMeter() }
    }

    private func check(_ status: OSStatus, _ step: String) -> Bool {
        if status != noErr { NSLog("Music sync: couldn't %@ (%d)", step, status) }
        return status == noErr
    }
}

/// Runs a listener about 30 times a second and reports how bright the light should be.
final class MusicSync {
    /// Called with a brightness multiplier, 0...1, and whether any sound is playing.
    var onLevel: ((Double, Bool) -> Void)?

    /// System audio capture needs macOS 14.2.
    static var isSupported: Bool {
        if #available(macOS 14.2, *) { return true }
        return false
    }

    private var listener: Any?
    private var timer: Timer?

    func start() {
        guard timer == nil, #available(macOS 14.2, *) else { return }
        let listener = MusicListener()
        self.listener = listener
        listener.start()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            let meter = listener.current
            // Go back to a steady light when the music stops.
            let playing = meter.silence < 2
            self?.onLevel?(playing ? 0.2 + 0.8 * meter.pulse : 1, playing)
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        guard timer != nil else { return }
        timer?.invalidate()
        timer = nil
        if #available(macOS 14.2, *) { (listener as? MusicListener)?.stop() }
        listener = nil
        onLevel?(1, false)
    }
}

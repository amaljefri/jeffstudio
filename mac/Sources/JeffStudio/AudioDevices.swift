import AudioToolbox
import CoreAudio
import Foundation

struct AudioDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let ins: Int
    let outs: Int
}

/// Small Core Audio helpers.
enum CA {
    static func addr(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func ids(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> [AudioObjectID] {
        var a = addr(sel)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(obj, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &list) == noErr else { return [] }
        return list
    }

    static func string(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> String? {
        var a = addr(sel)
        var cf: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &cf) == noErr, let cf else { return nil }
        return cf.takeRetainedValue() as String
    }

    static func u32(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> UInt32? {
        var a = addr(sel)
        var v: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &v) == noErr else { return nil }
        return v
    }

    static func i32(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> Int32? {
        var a = addr(sel)
        var v: Int32 = 0
        var size = UInt32(MemoryLayout<Int32>.size)
        guard AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &v) == noErr else { return nil }
        return v
    }

    static func channels(_ id: AudioDeviceID, input: Bool) -> Int {
        var a = addr(kAudioDevicePropertyStreamConfiguration, input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, raw) == noErr else { return 0 }
        let abl = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return abl.reduce(0) { $0 + Int($1.mNumberChannels) }
    }
}

enum AudioDevices {
    static func all() -> [AudioDevice] {
        CA.ids(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices).compactMap { id in
            guard let uid = CA.string(id, kAudioDevicePropertyDeviceUID) else { return nil }
            let name = CA.string(id, kAudioObjectPropertyName) ?? uid
            if name.hasPrefix("JeffStudio-") { return nil }   // our private mixer devices
            return AudioDevice(id: id, uid: uid, name: name, ins: CA.channels(id, input: true), outs: CA.channels(id, input: false))
        }
    }

    static var inputs: [AudioDevice] { all().filter { $0.ins > 0 } }
    static var outputs: [AudioDevice] { all().filter { $0.outs > 0 } }

    static func id(uid: String) -> AudioDeviceID? {
        guard !uid.isEmpty else { return nil }
        return all().first { $0.uid == uid }?.id
    }

    static func defaultOutput() -> AudioDeviceID? {
        let v = CA.u32(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice)
        return (v ?? 0) == 0 ? nil : v
    }

    static func defaultOutputUID() -> String? {
        guard let id = defaultOutput() else { return nil }
        return CA.string(id, kAudioDevicePropertyDeviceUID)
    }

    static var blackHole: AudioDevice? {
        outputs.first { $0.name.lowercased().contains("blackhole") }
    }

    @discardableResult
    static func setDevice(_ unit: AudioUnit?, _ id: AudioDeviceID) -> Bool {
        guard let unit else { return false }
        var dev = id
        return AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                    &dev, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr
    }
}

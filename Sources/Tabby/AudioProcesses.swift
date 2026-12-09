import CoreAudio
import Foundation

/// Danh sách tiến trình đang phát / thu âm (CoreAudio). Kết quả được dùng chung trong 1,5 giây
/// để nhạc (NowPlaying) và micro (DeviceMonitor) không phải quét hai lần.
enum AudioProcesses {
    struct Entry { let pid: pid_t; let bundleID: String; let output: Bool; let input: Bool }

    private static let lock = NSLock()
    private static var cache: (time: Date, entries: [Entry])?

    static func snapshot() -> [Entry] {
        lock.lock(); defer { lock.unlock() }
        if let c = cache, Date().timeIntervalSince(c.time) < 1.5 { return c.entries }
        let entries = scan()
        cache = (Date(), entries)
        return entries
    }

    private static func scan() -> [Entry] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }

        func flag(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
            var v: UInt32 = 0
            var s = UInt32(MemoryLayout<UInt32>.size)
            var a = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            return AudioObjectGetPropertyData(id, &a, 0, nil, &s, &v) == noErr && v != 0
        }

        var result: [Entry] = []
        for id in ids {
            let out = flag(id, kAudioProcessPropertyIsRunningOutput)
            let inp = flag(id, kAudioProcessPropertyIsRunningInput)
            guard out || inp else { continue } // chỉ đọc thêm thông tin cho tiến trình đang hoạt động
            var pid: pid_t = 0
            var ps = UInt32(MemoryLayout<pid_t>.size)
            var pa = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyPID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectGetPropertyData(id, &pa, 0, nil, &ps, &pid)
            var bundle: Unmanaged<CFString>?
            var bs = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var ba = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectGetPropertyData(id, &ba, 0, nil, &bs, &bundle)
            result.append(Entry(pid: pid, bundleID: bundle?.takeRetainedValue() as String? ?? "", output: out, input: inp))
        }
        return result
    }
}

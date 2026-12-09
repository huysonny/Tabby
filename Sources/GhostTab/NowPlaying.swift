import AppKit
import Combine
import CoreAudio

/// Đang phát gì: Spotify / Apple Music (qua AppleScript) và YouTube trong trình duyệt
/// (CoreAudio cho biết trình duyệt có đang phát tiếng không, AppleScript lấy tiêu đề tab YouTube).
final class NowPlaying: ObservableObject {
    static let shared = NowPlaying()

    enum Source: String { case spotify, music, youtube }

    struct Track: Equatable, Identifiable {
        var id: String { source.rawValue }
        var source: Source
        var player: String        // tên app để gửi lệnh AppleScript
        var title: String
        var artist: String
        var isPlaying: Bool
        var artworkURL: URL?
        var position: Double
        var duration: Double
    }

    /// Tất cả nguồn đang có (đang phát xếp trước). Có thể vừa nghe Spotify vừa xem YouTube.
    @Published private(set) var tracks: [Track] = []
    /// Nguồn chính (để hiển thị gọn)
    var track: Track? { tracks.first }
    var playing: [Track] { tracks.filter(\.isPlaying) }
    private var timer: Timer?
    private let queue = DispatchQueue(label: "ghosttab.nowplaying")
    private var lastYouTube: (track: Track, seen: Date)?

    private static let players: [(name: String, bundle: String, source: Source)] = [
        ("Spotify", "com.spotify.client", .spotify),
        ("Music", "com.apple.Music", .music),
    ]

    /// Trình duyệt hỗ trợ: tên AppleScript, bundle id, tiền tố bundle id của tiến trình phát âm thanh, kiểu Safari hay Chrome
    private static let browsers: [(name: String, bundle: String, audioPrefix: String, safari: Bool)] = [
        ("Google Chrome", "com.google.Chrome", "com.google.Chrome", false),
        ("Arc", "company.thebrowser.Browser", "company.thebrowser", false),
        ("Microsoft Edge", "com.microsoft.edgemac", "com.microsoft.edgemac", false),
        ("Brave Browser", "com.brave.Browser", "com.brave.Browser", false),
        ("Safari", "com.apple.Safari", "com.apple.WebKit", true),
    ]

    func start() {
        guard timer == nil else { return }
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll() }
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func poll() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let players = Self.players.filter { running.contains($0.bundle) }
        let browsers = Self.browsers.filter { running.contains($0.bundle) }
        guard !players.isEmpty || !browsers.isEmpty else {
            if !tracks.isEmpty { tracks = [] }
            return
        }
        queue.async {
            var candidates: [Track] = players.compactMap { Self.read(player: $0.name, source: $0.source) }

            // YouTube: chỉ hỏi trình duyệt khi nó đang phát âm thanh
            let audio = Self.bundlesPlayingAudio()
            var youtube: Track?
            for b in browsers where audio.contains(where: { $0.hasPrefix(b.audioPrefix) }) {
                if let (title, url) = Self.youTubeTab(browser: b.name, safari: b.safari) {
                    // Thử đọc tiến độ video bằng JavaScript (nếu trình duyệt cho phép)
                    let info = Self.youTubeJS(browser: b.name, safari: b.safari,
                        js: "var v=document.querySelector('video'); v ? (v.currentTime+'|'+v.duration+'|'+v.paused) : ''")?
                        .components(separatedBy: "|")
                    youtube = Track(source: .youtube, player: b.name, title: title, artist: "YouTube · \(b.name)",
                                    isPlaying: info?.count == 3 ? info![2] != "true" : true,
                                    artworkURL: Self.youTubeThumbnail(url),
                                    position: Double(info?.first ?? "") ?? 0,
                                    duration: info?.count == 3 ? (Double(info![1]) ?? 0) : 0)
                    break
                }
            }
            DispatchQueue.main.async {
                if let youtube {
                    self.lastYouTube = (youtube, Date())
                    candidates.append(youtube)
                } else if var last = self.lastYouTube?.track, Date().timeIntervalSince(self.lastYouTube!.seen) < 60 {
                    last.isPlaying = false // tạm dừng: vẫn giữ 1 phút để bấm phát lại
                    candidates.append(last)
                }
                // Đang phát xếp trước, giữ thứ tự ổn định giữa các nguồn
                let sorted = candidates.filter(\.isPlaying) + candidates.filter { !$0.isPlaying }
                if self.tracks != sorted { self.tracks = sorted }
            }
        }
    }

    // MARK: - Spotify / Music

    private static func read(player: String, source: Source) -> Track? {
        let artwork = player == "Spotify" ? "artwork url of current track" : "\"\""
        let src = """
        tell application "\(player)"
            if player state is stopped then return ""
            set sep to ASCII character 31
            return (name of current track) & sep & (artist of current track) & sep & (player state as string) & sep & (\(artwork)) & sep & (player position as string) & sep & ((duration of current track) as string)
        end tell
        """
        var err: NSDictionary?
        guard let out = NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue, !out.isEmpty else { return nil }
        let f = out.components(separatedBy: "\u{1F}")
        guard f.count >= 6 else { return nil }
        var duration = Double(f[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        if player == "Spotify" { duration /= 1000 } // Spotify trả về mili giây
        return Track(source: source, player: player, title: f[0], artist: f[1], isPlaying: f[2] == "playing",
                     artworkURL: f[3].isEmpty ? nil : URL(string: f[3]),
                     position: Double(f[4].replacingOccurrences(of: ",", with: ".")) ?? 0, duration: duration)
    }

    // MARK: - YouTube

    /// Ảnh thumbnail 16:9 của video: https://i.ytimg.com/vi/<id>/mqdefault.jpg
    static func youTubeThumbnail(_ url: String) -> URL? {
        guard let comps = URLComponents(string: url) else { return nil }
        var id = comps.queryItems?.first(where: { $0.name == "v" })?.value
        if id == nil, comps.path.hasPrefix("/shorts/") { id = comps.path.components(separatedBy: "/").dropFirst(2).first }
        guard let id, !id.isEmpty else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")
    }

    private static func youTubeTab(browser: String, safari: Bool) -> (String, String)? {
        let titleProp = safari ? "name" : "title"
        let src = """
        tell application "\(browser)"
            repeat with w in windows
                repeat with t in tabs of w
                    set u to URL of t
                    if u contains "youtube.com/watch" or u contains "music.youtube.com" or u contains "youtube.com/shorts" then return (\(titleProp) of t) & (ASCII character 31) & u
                end repeat
            end repeat
        end tell
        return ""
        """
        var err: NSDictionary?
        guard let out = NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue, !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "\u{1F}")
        var title = parts[0]
        let url = parts.count > 1 ? parts[1] : ""
        for suffix in [" - YouTube Music", " - YouTube"] where title.hasSuffix(suffix) { title = String(title.dropLast(suffix.count)) }
        // Bỏ số thông báo kiểu "(3) "
        if title.hasPrefix("("), let close = title.firstIndex(of: ")") { title = String(title[title.index(after: close)...]).trimmingCharacters(in: .whitespaces) }
        return (title, url)
    }

    /// Bundle id của các tiến trình đang phát âm thanh (CoreAudio, macOS 14.2+).
    private static func bundlesPlayingAudio() -> [String] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }

        var result: [String] = []
        for id in ids {
            var running: UInt32 = 0
            var rSize = UInt32(MemoryLayout<UInt32>.size)
            var rAddr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningOutput,
                                                   mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(id, &rAddr, 0, nil, &rSize, &running) == noErr, running != 0 else { continue }
            var bundle: Unmanaged<CFString>?
            var bSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var bAddr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID,
                                                   mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            if AudioObjectGetPropertyData(id, &bAddr, 0, nil, &bSize, &bundle) == noErr, let b = bundle?.takeRetainedValue() {
                result.append(b as String)
            }
        }
        return result
    }

    // MARK: - Điều khiển

    /// Chạy JavaScript trong tab YouTube đầu tiên. Cần bật "Allow JavaScript from Apple Events"
    /// (Chrome: View → Developer; Safari: Develop). Trả nil nếu không được phép.
    static func youTubeJS(browser: String, safari: Bool, js: String) -> String? {
        let escaped = js.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let run = safari ? "do JavaScript \"\(escaped)\" in t" : "execute t javascript \"\(escaped)\""
        let src = """
        tell application "\(browser)"
            repeat with w in windows
                repeat with t in tabs of w
                    set u to URL of t
                    if u contains "youtube.com/watch" or u contains "music.youtube.com" or u contains "youtube.com/shorts" then
                        set r to \(run)
                        if r is missing value then return ""
                        return r as string
                    end if
                end repeat
            end repeat
        end tell
        return ""
        """
        var err: NSDictionary?
        let out = NSAppleScript(source: src)?.executeAndReturnError(&err)
        if err != nil { return nil }
        return out?.stringValue
    }

    private func youTube(_ t: Track, js: String, fallbackKey: Int32) {
        let safari = Self.browsers.first { $0.name == t.player }?.safari ?? false
        queue.async {
            if Self.youTubeJS(browser: t.player, safari: safari, js: js) == nil {
                DispatchQueue.main.async { self.mediaKey(fallbackKey) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.poll() }
        }
    }

    private func command(_ cmd: String, player: String?) {
        guard let player else { return }
        queue.async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"\(player)\" to \(cmd)")?.executeAndReturnError(&err)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.poll() }
        }
    }

    /// YouTube không có lệnh AppleScript → gửi phím media (Play/Next/Prev) như bàn phím Mac.
    private func mediaKey(_ key: Int32) {
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
            let data1 = Int((key << 16) | ((down ? 0xA : 0xB) << 8))
            let ev = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0,
                                        windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1)
            ev?.cgEvent?.post(tap: .cghidEventTap)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.poll() }
    }

    private static let NX_KEYTYPE_PLAY: Int32 = 16, NX_KEYTYPE_NEXT: Int32 = 17, NX_KEYTYPE_PREVIOUS: Int32 = 18

    func playPause(_ t: Track? = nil) {
        guard let t = t ?? track else { return }
        if t.source == .youtube {
            youTube(t, js: "var v=document.querySelector('video'); if(v){ v.paused ? v.play() : v.pause(); } 'ok'", fallbackKey: Self.NX_KEYTYPE_PLAY)
        } else { command("playpause", player: t.player) }
    }

    func next(_ t: Track? = nil) {
        guard let t = t ?? track else { return }
        if t.source == .youtube {
            youTube(t, js: "var b=document.querySelector('.ytp-next-button'); if(b){ b.click(); } 'ok'", fallbackKey: Self.NX_KEYTYPE_NEXT)
        } else { command("next track", player: t.player) }
    }

    func previous(_ t: Track? = nil) {
        guard let t = t ?? track else { return }
        if t.source == .youtube {
            youTube(t, js: "var v=document.querySelector('video'); if(v){ v.currentTime = 0; } 'ok'", fallbackKey: Self.NX_KEYTYPE_PREVIOUS)
        } else { command("previous track", player: t.player) }
    }
}

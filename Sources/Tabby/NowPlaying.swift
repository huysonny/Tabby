import AppKit
import Combine
import CoreAudio
import ScriptingBridge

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

        var withoutProgress: Track { var t = self; t.position = 0; t.duration = 0; return t }
    }

    /// Tất cả nguồn đang có (đang phát xếp trước). Có thể vừa nghe Spotify vừa xem YouTube.
    @Published private(set) var tracks: [Track] = []
    /// Tai thỏ đang mở → cần tiến độ bài / video. Thu gọn thì không hỏi tiến độ để đỡ tốn CPU.
    var wantsProgress = false

    /// AppleScript đã dịch sẵn (dịch lại mỗi 2 giây khá tốn CPU). Chỉ dùng trên `queue`.
    private static var compiled: [String: NSAppleScript] = [:]
    private static func script(_ source: String) -> NSAppleScript? {
        if let s = compiled[source] { return s }
        guard let s = NSAppleScript(source: source) else { return nil }
        var err: NSDictionary?
        s.compileAndReturnError(&err)
        if compiled.count > 30 { compiled.removeAll() }
        compiled[source] = s
        return s
    }
    /// Nguồn chính (để hiển thị gọn)
    var track: Track? { tracks.first }
    var playing: [Track] { tracks.filter(\.isPlaying) }
    private var timer: Timer?
    private let queue = DispatchQueue(label: "ghosttab.nowplaying")
    private var lastYouTube: (track: Track, seen: Date)?
    /// Trình duyệt bắt đầu phát tiếng từ lúc nào (chỉ dùng trên `queue`)
    private var browserAudioSince: [String: Date] = [:]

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
        let recentlyPlaying = lastYouTube.map { $0.track.isPlaying && Date().timeIntervalSince($0.seen) < 6 } ?? false
        queue.async {
            var candidates: [Track] = players.compactMap { Self.read(player: $0.name, source: $0.source) }

            // YouTube: chỉ hỏi trình duyệt khi nó đang phát âm thanh
            let audio = Self.bundlesPlayingAudio()
            let now = Date()
            var youtube: Track?
            for b in browsers {
                guard audio.contains(where: { $0.hasPrefix(b.audioPrefix) }) else {
                    self.browserAudioSince[b.name] = nil
                    continue
                }
                let since = self.browserAudioSince[b.name] ?? now
                self.browserAudioSince[b.name] = since
                let tab = b.safari ? Self.youTubeTab(browser: b.name, safari: true) : Self.chromiumYouTube(bundle: b.bundle)
                if tab == nil { Self.logOnce("notab-\(b.name)", "nhạc: \(b.name) đang phát tiếng nhưng không thấy tab YouTube") }
                if let (title, url, activeURL) = tab {
                    // Đang mở trang chủ / tìm kiếm YouTube → tiếng có thể là preview khi rê chuột:
                    // chỉ tính khi phát liên tục ≥ 3 giây. Đang mở trang video → hiện ngay.
                    let onVideoPage = ["youtube.com/watch", "youtube.com/shorts", "music.youtube.com"].contains { activeURL.contains($0) }
                    let previewLikely = activeURL.contains("youtube.com") && !onVideoPage
                    if previewLikely && now.timeIntervalSince(since) < 3 && !recentlyPlaying { continue }
                    // Tiến độ video (JavaScript, nếu trình duyệt cho phép) — chỉ khi tai thỏ đang mở
                    let progressJS = "var v=document.querySelector('video'); v ? (v.currentTime+'|'+v.duration+'|'+v.paused) : ''"
                    let info = self.wantsProgress
                        ? (b.safari ? Self.youTubeJS(browser: b.name, safari: true, js: progressJS) : Self.chromiumJS(bundle: b.bundle, js: progressJS))?
                            .components(separatedBy: "|")
                        : nil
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
                // Thu gọn: bỏ qua thay đổi chỉ về tiến độ để tai thỏ không phải vẽ lại mỗi 2 giây
                let changed = self.wantsProgress ? self.tracks != sorted
                    : self.tracks.map(\.withoutProgress) != sorted.map(\.withoutProgress)
                if changed {
                    let summary = { (t: [Track]) in t.map { "\($0.source.rawValue)\($0.isPlaying ? "▶" : "⏸")" }.joined(separator: ",") }
                    if summary(self.tracks) != summary(sorted) { Log.write("nhạc: [\(summary(sorted))]") }
                    self.tracks = sorted
                }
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
        let result = Self.script(src)?.executeAndReturnError(&err)
        if let err { logOnce("player-\(player)", "nhạc: AppleScript tới \(player) lỗi: \(err[NSAppleScript.errorMessage] ?? err)") }
        guard let out = result?.stringValue, !out.isEmpty else { return nil }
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

    /// Tab YouTube đang xem: (tiêu đề, URL, URL tab đang mở ở cửa sổ trước nhất).
    private static func youTubeTab(browser: String, safari: Bool) -> (title: String, url: String, activeURL: String)? {
        let titleProp = safari ? "name" : "title"
        let activeTab = safari ? "current tab" : "active tab"
        let src = """
        tell application "\(browser)"
            set sep to ASCII character 31
            set a to ""
            try
                set a to URL of \(activeTab) of front window
            end try
            -- Ưu tiên tab đang mở nếu đó là trang video
            try
                set t to \(activeTab) of front window
                set u to URL of t
                if u contains "youtube.com/watch" or u contains "music.youtube.com" or u contains "youtube.com/shorts" then return a & sep & (\(titleProp) of t) & sep & u
            end try
            repeat with w in windows
                repeat with t in tabs of w
                    set u to URL of t
                    if u contains "youtube.com/watch" or u contains "music.youtube.com" or u contains "youtube.com/shorts" then return a & sep & (\(titleProp) of t) & sep & u
                end repeat
            end repeat
        end tell
        return ""
        """
        var err: NSDictionary?
        let result = Self.script(src)?.executeAndReturnError(&err)
        if let err { logOnce("youtube-\(browser)", "nhạc: AppleScript tới \(browser) lỗi: \(err[NSAppleScript.errorMessage] ?? err)") }
        guard let out = result?.stringValue, !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "\u{1F}")
        guard parts.count >= 3 else { return nil }
        let activeURL = parts[0]
        var title = parts[1]
        let url = parts[2]
        for suffix in [" - YouTube Music", " - YouTube"] where title.hasSuffix(suffix) { title = String(title.dropLast(suffix.count)) }
        // Bỏ số thông báo kiểu "(3) "
        if title.hasPrefix("("), let close = title.firstIndex(of: ")") { title = String(title[title.index(after: close)...]).trimmingCharacters(in: .whitespaces) }
        return (title, url, activeURL)
    }

    /// Ghi log tối đa 1 lần / 5 phút cho mỗi loại lỗi (chỉ dùng trên `queue`)
    private static var loggedAt: [String: Date] = [:]
    private static func logOnce(_ key: String, _ message: String) {
        if let t = loggedAt[key], Date().timeIntervalSince(t) < 300 { return }
        loggedAt[key] = Date()
        Log.write(message)
    }

    /// Bundle id của các tiến trình đang phát âm thanh
    private static func bundlesPlayingAudio() -> [String] {
        AudioProcesses.snapshot().filter(\.output).map(\.bundleID)
    }

    // MARK: - Điều khiển

    // MARK: - Chrome / Edge / Brave / Arc qua ScriptingBridge, gọi đích danh theo PID

    /// Các tiến trình trình duyệt có giao diện. Bỏ qua phiên bản chạy ngầm (vd. công cụ tự động hoá mở Chrome
    /// với --user-data-dir riêng): gọi theo tên app có thể bị macOS chuyển nhầm sang phiên bản đó.
    private static func uiPIDs(_ bundle: String) -> [pid_t] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
            .filter { $0.activationPolicy == .regular }.map(\.processIdentifier)
    }

    private static func isVideoURL(_ u: String) -> Bool {
        ["youtube.com/watch", "music.youtube.com", "youtube.com/shorts"].contains { u.contains($0) }
    }

    /// Tab YouTube đang xem: ưu tiên tab đang mở của các cửa sổ (cửa sổ trước nhất trước), rồi mới tới mọi tab.
    /// URL của tất cả tab trong một cửa sổ được lấy trong một lần hỏi.
    private static func findChromiumVideoTab(bundle: String) -> (tab: SBObject, title: String, url: String, activeURL: String)? {
        for pid in uiPIDs(bundle) {
            guard let app = SBApplication(processIdentifier: pid) else { continue }
            app.timeout = 120 // tối đa 2 giây (đơn vị 1/60 s)
            guard let windows = app.value(forKey: "windows") as? SBElementArray, windows.count > 0 else { continue }
            var activeURL = ""
            for i in 0..<windows.count {
                guard let w = windows.object(at: i) as? SBObject, let tab = w.value(forKey: "activeTab") as? SBObject else { continue }
                let u = tab.value(forKey: "URL") as? String ?? ""
                if i == 0 { activeURL = u }
                if isVideoURL(u) { return (tab, tab.value(forKey: "title") as? String ?? "", u, activeURL) }
            }
            for i in 0..<windows.count {
                guard let w = windows.object(at: i) as? SBObject, let tabs = w.value(forKey: "tabs") as? SBElementArray,
                      let urls = tabs.value(forKey: "URL") as? [String], let j = urls.firstIndex(where: isVideoURL),
                      let tab = tabs.object(at: j) as? SBObject else { continue }
                return (tab, tab.value(forKey: "title") as? String ?? "", urls[j], activeURL)
            }
        }
        return nil
    }

    private static func chromiumYouTube(bundle: String) -> (String, String, String)? {
        guard let f = findChromiumVideoTab(bundle: bundle) else { return nil }
        return (cleanTitle(f.title), f.url, f.activeURL)
    }

    /// Chạy JavaScript trong tab YouTube. Cần bật "Allow JavaScript from Apple Events" (View → Developer). nil nếu không được.
    static func chromiumJS(bundle: String, js: String) -> String? {
        guard let f = findChromiumVideoTab(bundle: bundle),
              let r = f.tab.perform(NSSelectorFromString("executeJavascript:"), with: js)?.takeUnretainedValue() else { return nil }
        return (r as? String) ?? (r as? NSNumber)?.stringValue
    }

    private static func cleanTitle(_ raw: String) -> String {
        var title = raw
        for suffix in [" - YouTube Music", " - YouTube"] where title.hasSuffix(suffix) { title = String(title.dropLast(suffix.count)) }
        if title.hasPrefix("("), let close = title.firstIndex(of: ")") { title = String(title[title.index(after: close)...]).trimmingCharacters(in: .whitespaces) }
        return title
    }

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
        let out = Self.script(src)?.executeAndReturnError(&err)
        if err != nil { return nil }
        return out?.stringValue
    }

    private func youTube(_ t: Track, js: String, fallbackKey: Int32) {
        let b = Self.browsers.first { $0.name == t.player }
        let safari = b?.safari ?? false
        queue.async {
            let ok = safari ? Self.youTubeJS(browser: t.player, safari: true, js: js) : Self.chromiumJS(bundle: b?.bundle ?? "", js: js)
            if ok == nil {
                DispatchQueue.main.async { self.mediaKey(fallbackKey) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.poll() }
        }
    }

    private func command(_ cmd: String, player: String?) {
        guard let player else { return }
        queue.async {
            var err: NSDictionary?
            Self.script("tell application \"\(player)\" to \(cmd)")?.executeAndReturnError(&err)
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

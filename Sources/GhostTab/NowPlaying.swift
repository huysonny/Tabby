import AppKit
import Combine

/// Bài đang phát trên Spotify / Apple Music, đọc qua AppleScript (chỉ khi app đó đang mở).
final class NowPlaying: ObservableObject {
    static let shared = NowPlaying()

    struct Track: Equatable {
        var player: String
        var title: String
        var artist: String
        var isPlaying: Bool
        var artworkURL: URL?
        var position: Double
        var duration: Double
    }

    @Published private(set) var track: Track?
    private var timer: Timer?
    private let queue = DispatchQueue(label: "ghosttab.nowplaying")

    private static let players: [(name: String, bundle: String)] = [
        ("Spotify", "com.spotify.client"),
        ("Music", "com.apple.Music"),
    ]

    func start() {
        guard timer == nil else { return }
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll() }
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func runningPlayers() -> [String] {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        return Self.players.filter { running.contains($0.bundle) }.map(\.name)
    }

    private func poll() {
        let players = runningPlayers()
        guard !players.isEmpty else { if track != nil { track = nil }; return }
        queue.async {
            var best: Track?
            for p in players {
                guard let t = Self.read(player: p) else { continue }
                if best == nil || (t.isPlaying && best?.isPlaying == false) { best = t }
            }
            DispatchQueue.main.async { if self.track != best { self.track = best } }
        }
    }

    private static func read(player: String) -> Track? {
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
        return Track(player: player, title: f[0], artist: f[1], isPlaying: f[2] == "playing",
                     artworkURL: f[3].isEmpty ? nil : URL(string: f[3]),
                     position: Double(f[4].replacingOccurrences(of: ",", with: ".")) ?? 0, duration: duration)
    }

    func command(_ cmd: String) {
        guard let player = track?.player else { return }
        queue.async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"\(player)\" to \(cmd)")?.executeAndReturnError(&err)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.poll() }
        }
    }

    func playPause() { command("playpause") }
    func next() { command("next track") }
    func previous() { command("previous track") }
}

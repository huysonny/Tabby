import Foundation

enum Paths {
    static let supportDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("GhostTab", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static var socket: String { supportDir.appendingPathComponent("agents.sock").path }
    static var claudeUsage: URL { supportDir.appendingPathComponent("claude-usage.json") }
    static var clipboardIndex: URL { supportDir.appendingPathComponent("clipboard.json") }
    static let clipboardImages: URL = {
        let dir = supportDir.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static var claudeSettings: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    /// Đường dẫn binary đang chạy (bên trong GhostTab.app/Contents/MacOS/GhostTab).
    static var executable: String {
        Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
    }
}

import Foundation

enum Paths {
    static let supportDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Tabby", isDirectory: true)
        // Chuyển dữ liệu cũ (clipboard, usage...) từ khi app còn tên GhostTab
        let legacy = base.appendingPathComponent("GhostTab", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path), FileManager.default.fileExists(atPath: legacy.path) {
            try? FileManager.default.moveItem(at: legacy, to: dir)
        }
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

    /// Đường dẫn binary đang chạy (bên trong Tabby.app/Contents/MacOS/Tabby).
    static var executable: String {
        Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
    }
}

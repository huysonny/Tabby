import Foundation

/// Lượng dùng Claude được chia sẻ giữa statusLine (ghi) và notch (đọc).
struct ClaudeUsage: Codable, Equatable {
    struct Window: Codable, Equatable {
        var usedPercentage: Double
        var resetsAt: Double?

        /// Đã qua mốc làm mới → hạn mức đã về 0, dù Claude Code chưa gửi số mới (chỉ gửi khi đang dùng)
        var isExpired: Bool { resetsAt.map { Date().timeIntervalSince1970 >= $0 } ?? false }

        /// Số liệu đúng ở thời điểm hiện tại
        var current: Window { isExpired ? Window(usedPercentage: 0, resetsAt: nil) : self }
    }
    struct SessionStat: Codable, Equatable {
        var model: String?
        var contextPercentage: Double?
        var costUSD: Double?
        var cwd: String?
        var updated: Double
        /// Hạn mức của riêng phiên này (các phiên có thể đăng nhập tài khoản / tổ chức khác nhau)
        var fiveHour: Window?
        var sevenDay: Window?
        /// Tài khoản Claude của phiên (email, tổ chức) — đọc từ file cấu hình Claude Code của phiên đó
        var accountEmail: String?
        var accountOrg: String?

        /// "huynt · EzCloud" — rút gọn để không lộ email đầy đủ trên tai thỏ
        var accountShort: String? {
            guard let e = accountEmail else { return accountOrg }
            let name = e.split(separator: "@").first.map(String.init) ?? e
            return [name, accountOrg].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }
    var fiveHour: Window?
    var sevenDay: Window?
    var sessions: [String: SessionStat] = [:]
    var updated: Double = 0

    static func load() -> ClaudeUsage? {
        guard let data = try? Data(contentsOf: Paths.claudeUsage) else { return nil }
        return try? JSONDecoder().decode(ClaudeUsage.self, from: data)
    }
}

/// Chế độ `Tabby --statusline`: nhận JSON status của Claude Code, lưu usage cho notch,
/// rồi in dòng trạng thái (hoặc chuyển cho statusLine cũ của bạn nếu có).
enum StatusLineClient {
    static func run() {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        let json = (try? JSONSerialization.jsonObject(with: input)) as? [String: Any] ?? [:]
        let now = Date().timeIntervalSince1970

        var usage = ClaudeUsage.load() ?? ClaudeUsage()
        if let rl = json["rate_limits"] as? [String: Any] {
            usage.fiveHour = window(rl["five_hour"]) ?? usage.fiveHour
            usage.sevenDay = window(rl["seven_day"]) ?? usage.sevenDay
        }
        let model = (json["model"] as? [String: Any])?["display_name"] as? String
        let ctx = (json["context_window"] as? [String: Any])?["used_percentage"] as? Double
        let cost = (json["cost"] as? [String: Any])?["total_cost_usd"] as? Double
        if let sid = json["session_id"] as? String {
            let old = usage.sessions[sid]
            let rl = json["rate_limits"] as? [String: Any]
            let account = claudeAccount()
            usage.sessions[sid] = .init(model: model, contextPercentage: ctx, costUSD: cost,
                                        cwd: json["cwd"] as? String, updated: now,
                                        fiveHour: window(rl?["five_hour"]) ?? old?.fiveHour,
                                        sevenDay: window(rl?["seven_day"]) ?? old?.sevenDay,
                                        accountEmail: account?.email ?? old?.accountEmail,
                                        accountOrg: account?.org ?? old?.accountOrg)
        }
        usage.sessions = usage.sessions.filter { now - $0.value.updated < 24 * 3600 }
        usage.updated = now
        if let data = try? JSONEncoder().encode(usage) { try? data.write(to: Paths.claudeUsage, options: .atomic) }

        if let original = HookInstaller.originalStatusLineCommand(), !original.isEmpty {
            FileHandle.standardOutput.write(runShell(original, stdin: input))
            return
        }
        var parts: [String] = []
        if let model { parts.append(model) }
        if let ctx { parts.append("ctx \(Int(ctx))%") }
        if let w = usage.fiveHour { parts.append("5h \(Int(w.usedPercentage))%") }
        if let w = usage.sevenDay { parts.append("7d \(Int(w.usedPercentage))%") }
        if let cost { parts.append(String(format: "$%.2f", cost)) }
        print(parts.joined(separator: " · "))
    }

    /// Tài khoản đang đăng nhập của phiên gọi statusline. Lệnh statusline chạy như tiến trình con của Claude Code,
    /// nên thừa hưởng CLAUDE_CONFIG_DIR (nếu mỗi tài khoản dùng một thư mục cấu hình riêng).
    /// Chỉ đọc mục "oauthAccount" (email, tên tổ chức); token đăng nhập nằm trong Keychain, không có ở đây.
    private static func claudeAccount() -> (email: String?, org: String?)? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var files: [URL] = []
        if let dir = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"], !dir.isEmpty {
            files.append(URL(fileURLWithPath: (dir as NSString).expandingTildeInPath).appendingPathComponent(".claude.json"))
        } else {
            files.append(home.appendingPathComponent(".claude.json"))
            files.append(home.appendingPathComponent(".claude/.claude.json"))
        }
        for f in files {
            guard let data = try? Data(contentsOf: f),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let acc = json["oauthAccount"] as? [String: Any] else { continue }
            let email = acc["emailAddress"] as? String
            let org = acc["organizationName"] as? String
            if email != nil || org != nil { return (email, org) }
        }
        return nil
    }

    private static func window(_ any: Any?) -> ClaudeUsage.Window? {
        guard let d = any as? [String: Any], let used = d["used_percentage"] as? Double else { return nil }
        return .init(usedPercentage: used, resetsAt: d["resets_at"] as? Double)
    }

    private static func runShell(_ command: String, stdin: Data) -> Data {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        let inPipe = Pipe(), outPipe = Pipe()
        p.standardInput = inPipe
        p.standardOutput = outPipe
        do { try p.run() } catch { return Data() }
        inPipe.fileHandleForWriting.write(stdin)
        try? inPipe.fileHandleForWriting.close()
        let out = outPipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return out
    }
}

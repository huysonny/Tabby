import Foundation

/// Cài / gỡ hooks + statusLine của Tabby trong ~/.claude/settings.json.
enum HookInstaller {
    static let events: [(name: String, matcher: String?, timeout: Int)] = [
        ("SessionStart", nil, 10),
        ("UserPromptSubmit", nil, 10),
        ("PermissionRequest", "*", 120),
        ("PreToolUse", "AskUserQuestion", 120),
        ("PostToolUse", "*", 10),
        ("Notification", "*", 10),
        ("Stop", nil, 10),
        ("StopFailure", nil, 10),
        ("SessionEnd", nil, 10),
    ]
    private static let originalKey = "_tabbyOriginalStatusLine"
    private static let legacyOriginalKey = "_ghosttabOriginalStatusLine" // tên cũ khi app còn tên GhostTab

    static var hookCommand: String { "'\(Paths.executable)' --hook" }
    static var statusLineCommand: String { "'\(Paths.executable)' --statusline" }

    private static func isOurs(_ cmd: String) -> Bool {
        (cmd.contains("Tabby") || cmd.contains("GhostTab")) && (cmd.contains("--hook") || cmd.contains("--statusline"))
    }

    /// Hooks còn trỏ tới đường dẫn cũ (GhostTab.app, hoặc app đã bị di chuyển) → cần cài lại.
    static var needsPathUpdate: Bool {
        let s = readSettings()
        let hooks = s["hooks"] as? [String: Any] ?? [:]
        var cmds = hooks.values.flatMap { commands(in: $0) }
        if let st = (s["statusLine"] as? [String: Any])?["command"] as? String { cmds.append(st) }
        return cmds.contains { isOurs($0) && !$0.contains(Paths.executable) }
    }

    /// Đổi khoá cũ sang khoá mới trong settings.
    private static func migrateLegacyKey(_ s: inout [String: Any]) {
        if let legacy = s[legacyOriginalKey] {
            if s[originalKey] == nil { s[originalKey] = legacy }
            s[legacyOriginalKey] = nil
        }
    }
    private static func isFigghost(_ cmd: String) -> Bool { cmd.contains("--figghost-") }

    static func readSettings() -> [String: Any] {
        guard let data = try? Data(contentsOf: Paths.claudeSettings),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    private static func write(_ settings: [String: Any]) throws {
        let url = Paths.claudeSettings
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) {
            let backup = url.deletingLastPathComponent().appendingPathComponent("settings.json.ghosttab-backup")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: url, to: backup)
        }
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: url, options: .atomic)
    }

    static var isInstalled: Bool {
        let hooks = readSettings()["hooks"] as? [String: Any] ?? [:]
        return commands(in: hooks["PermissionRequest"]).contains(where: isOurs)
    }

    static var hasFigghostHooks: Bool {
        let s = readSettings()
        let hooks = s["hooks"] as? [String: Any] ?? [:]
        let statusCmd = (s["statusLine"] as? [String: Any])?["command"] as? String ?? ""
        return hooks.values.contains { commands(in: $0).contains(where: isFigghost) } || isFigghost(statusCmd)
    }

    private static func commands(in groups: Any?) -> [String] {
        (groups as? [[String: Any]] ?? []).flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
    }

    /// Bỏ các hook group có lệnh thoả `predicate`.
    private static func strip(_ groups: Any?, where predicate: (String) -> Bool) -> [[String: Any]] {
        (groups as? [[String: Any]] ?? []).compactMap { group in
            var g = group
            let kept = (g["hooks"] as? [[String: Any]] ?? []).filter { !predicate(($0["command"] as? String) ?? "") }
            if kept.isEmpty { return nil }
            g["hooks"] = kept
            return g
        }
    }

    static func install(replaceFigghost: Bool) throws {
        var s = readSettings()
        migrateLegacyKey(&s)
        var hooks = s["hooks"] as? [String: Any] ?? [:]
        let remove: (String) -> Bool = { isOurs($0) || (replaceFigghost && isFigghost($0)) }

        for (name, groups) in hooks {
            let cleaned = strip(groups, where: remove)
            hooks[name] = cleaned.isEmpty ? nil : cleaned
        }
        for e in events {
            var group: [String: Any] = ["hooks": [["type": "command", "command": hookCommand, "timeout": e.timeout]]]
            if let m = e.matcher { group["matcher"] = m }
            var list = hooks[e.name] as? [[String: Any]] ?? []
            list.append(group)
            hooks[e.name] = list
        }
        s["hooks"] = hooks

        // statusLine: giữ lại lệnh cũ để chạy nối tiếp
        let current = s["statusLine"] as? [String: Any]
        let currentCmd = current?["command"] as? String ?? ""
        if !isOurs(currentCmd) {
            if isFigghost(currentCmd) {
                if replaceFigghost {
                    s[originalKey] = s["_figghostOriginalStatusLine"] ?? NSNull()
                    s["_figghostOriginalStatusLine"] = nil
                } else {
                    s[originalKey] = current
                }
            } else {
                s[originalKey] = current ?? NSNull()
            }
        }
        if !isFigghost(currentCmd) || replaceFigghost {
            s["statusLine"] = ["type": "command", "command": statusLineCommand, "padding": 0]
        }
        try write(s)
    }

    static func uninstall() throws {
        var s = readSettings()
        migrateLegacyKey(&s)
        var hooks = s["hooks"] as? [String: Any] ?? [:]
        for (name, groups) in hooks {
            let cleaned = strip(groups, where: isOurs)
            hooks[name] = cleaned.isEmpty ? nil : cleaned
        }
        s["hooks"] = hooks.isEmpty ? nil : hooks
        if isOurs((s["statusLine"] as? [String: Any])?["command"] as? String ?? "") {
            let original = s[originalKey]
            s["statusLine"] = (original is NSNull) ? nil : original
        }
        s[originalKey] = nil
        try write(s)
    }

    /// Lệnh statusLine cũ của người dùng (để chạy nối tiếp sau khi Tabby ghi usage).
    static func originalStatusLineCommand() -> String? {
        let s = readSettings()
        let original = (s[originalKey] ?? s[legacyOriginalKey]) as? [String: Any]
        guard let cmd = original?["command"] as? String, !isOurs(cmd) else { return nil }
        return cmd
    }
}

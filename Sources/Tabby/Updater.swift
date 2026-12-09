import AppKit

/// Kiểm tra bản mới trên GitHub Releases, hỏi người dùng rồi tự tải và thay app.
final class Updater {
    static let shared = Updater()

    private let repo = "huysonny/Tabby"
    private var timer: Timer?
    private var checking = false
    private let d = UserDefaults.standard

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    struct Release {
        let version: String
        let notes: String
        let zipURL: URL
        let pageURL: URL?
    }

    func start() {
        guard timer == nil else { return }
        // Đợi app khởi động xong rồi mới kiểm tra
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.check(manual: false) }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.check(manual: false) }
    }

    /// manual = true: người dùng bấm "Kiểm tra cập nhật…" → luôn báo kết quả, bỏ qua "để sau" / "bỏ qua".
    func check(manual: Bool) {
        guard !checking else { return }
        if !manual {
            guard Settings.shared.autoCheckUpdates else { return }
            if let later = d.object(forKey: "updateRemindAfter") as? Date, later > Date() { return }
        }
        checking = true
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 20
        URLSession.shared.dataTask(with: req) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.checking = false
                guard let data, let release = Self.parse(data) else {
                    Log.write("cập nhật: không kiểm tra được \(error?.localizedDescription ?? "")")
                    if manual { self.alert("Không kiểm tra được bản mới", "Kiểm tra kết nối mạng rồi thử lại.") }
                    return
                }
                guard Self.isNewer(release.version, than: self.currentVersion) else {
                    if manual { self.alert("Bạn đang dùng bản mới nhất", "Tabby \(self.currentVersion)") }
                    return
                }
                if !manual && self.d.string(forKey: "updateSkippedVersion") == release.version { return }
                Log.write("cập nhật: có bản \(release.version) (đang dùng \(self.currentVersion))")
                self.prompt(release)
            }
        }.resume()
    }

    private static func parse(_ data: Data) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let assets = json["assets"] as? [[String: Any]],
              let zip = assets.compactMap({ $0["browser_download_url"] as? String }).first(where: { $0.hasSuffix(".zip") }),
              let zipURL = URL(string: zip) else { return nil }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return Release(version: version, notes: json["body"] as? String ?? "", zipURL: zipURL,
                       pageURL: (json["html_url"] as? String).flatMap(URL.init(string:)))
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }, pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    // MARK: - Hỏi người dùng

    private func prompt(_ r: Release) {
        let alert = NSAlert()
        alert.messageText = "Có bản Tabby \(r.version) mới"
        alert.informativeText = "Bạn đang dùng bản \(currentVersion).\n\n" + Self.plainNotes(r.notes)
        alert.addButton(withTitle: "Cập nhật ngay")
        alert.addButton(withTitle: "Để sau")
        alert.addButton(withTitle: "Bỏ qua bản này")
        alert.icon = NSApp.applicationIconImage
        bringToFront()
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            install(r)
        case .alertSecondButtonReturn:
            d.set(Date().addingTimeInterval(24 * 3600), forKey: "updateRemindAfter")
        default:
            d.set(r.version, forKey: "updateSkippedVersion")
        }
        restoreAccessory()
    }

    /// Rút gọn ghi chú release (bỏ khối lệnh, ký hiệu markdown) để hiện trong hộp thoại.
    private static func plainNotes(_ md: String) -> String {
        var out: [String] = []
        var inCode = false
        for line in md.components(separatedBy: "\n") {
            if line.hasPrefix("```") { inCode.toggle(); continue }
            if inCode || line.hasPrefix("### Cập nhật") || line.contains("brew upgrade") { continue }
            out.append(line.replacingOccurrences(of: "### ", with: "").replacingOccurrences(of: "**", with: ""))
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Tải và thay app

    private func install(_ r: Release) {
        Log.write("cập nhật: tải \(r.zipURL)")
        URLSession.shared.downloadTask(with: r.zipURL) { [weak self] file, _, error in
            guard let self else { return }
            guard let file else {
                DispatchQueue.main.async { self.alert("Tải bản mới thất bại", error?.localizedDescription ?? "") }
                return
            }
            do {
                let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("tabby-update-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
                let zip = tmp.appendingPathComponent("Tabby.zip")
                try FileManager.default.moveItem(at: file, to: zip)
                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-x", "-k", zip.path, tmp.path]
                try unzip.run(); unzip.waitUntilExit()
                let newApp = tmp.appendingPathComponent("Tabby.app")
                guard FileManager.default.fileExists(atPath: newApp.path) else { throw CocoaError(.fileReadCorruptFile) }
                DispatchQueue.main.async { self.replaceAndRelaunch(with: newApp) }
            } catch {
                DispatchQueue.main.async { self.alert("Cài bản mới thất bại", error.localizedDescription) }
            }
        }.resume()
    }

    /// Script nền: đợi Tabby thoát → thay app → bỏ quarantine → mở lại.
    private func replaceAndRelaunch(with newApp: URL) {
        let target = Bundle.main.bundlePath
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = """
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        rm -rf "\(target)" && ditto "\(newApp.path)" "\(target)"
        xattr -dr com.apple.quarantine "\(target)" 2>/dev/null
        open "\(target)"
        rm -rf "\(newApp.deletingLastPathComponent().path)"
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script]
        do {
            try p.run()
            Log.write("cập nhật: thay app và khởi động lại")
            NSApp.terminate(nil)
        } catch {
            alert("Cài bản mới thất bại", error.localizedDescription)
        }
    }

    // MARK: - Helpers

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        bringToFront()
        a.runModal()
        restoreAccessory()
    }

    private func bringToFront() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func restoreAccessory() {
        // Giữ icon Dock nếu cửa sổ Cài đặt đang mở
        if !NSApp.windows.contains(where: { $0.isVisible && $0.title == "Tabby" }) {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

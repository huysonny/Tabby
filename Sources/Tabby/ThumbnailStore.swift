import AppKit

/// Lưu ảnh cửa sổ xuống ổ đĩa để Tabby khởi động lại vẫn có ảnh cho cửa sổ đang minimize
/// (macOS không cho chụp cửa sổ đã minimize). Khoá = mã cửa sổ + mã tiến trình, để sau khi khởi động lại máy
/// (mã cửa sổ được dùng lại) không lấy nhầm ảnh của cửa sổ khác.
enum ThumbnailStore {
    private static let dir: URL = {
        let d = Paths.supportDir.appendingPathComponent("thumbs", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private static let queue = DispatchQueue(label: "tabby.thumbs", qos: .utility)
    private static var lastSaved: [String: Date] = [:]   // chỉ dùng trên main

    private static func key(_ wid: CGWindowID, _ pid: pid_t) -> String { "\(wid)-\(pid)" }
    private static func url(_ k: String) -> URL { dir.appendingPathComponent(k + ".jpg") }

    /// Ghi tối đa 1 lần / phút cho mỗi cửa sổ (ảnh mới nhất luôn có trong bộ nhớ, đĩa chỉ để dự phòng khi khởi động lại)
    static func save(_ cg: CGImage, wid: CGWindowID, pid: pid_t) {
        let k = key(wid, pid)
        if let t = lastSaved[k], Date().timeIntervalSince(t) < 60 { return }
        lastSaved[k] = Date()
        queue.async {
            let rep = NSBitmapImageRep(cgImage: cg)
            guard let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.75]) else { return }
            try? data.write(to: url(k), options: .atomic)
        }
    }

    static func load(wid: CGWindowID, pid: pid_t) -> NSImage? {
        NSImage(contentsOf: url(key(wid, pid)))
    }

    /// Giới hạn cứng: tối đa 150 ảnh (~10 MB), vượt thì xoá ảnh cũ nhất
    private static let maxFiles = 150

    /// Xoá ảnh của các cửa sổ đã đóng, và giữ tổng số ảnh dưới giới hạn
    static func prune(alive: Set<CGWindowID>) {
        queue.async {
            let fm = FileManager.default
            var files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            files.removeAll { f in
                guard let wid = f.lastPathComponent.split(separator: "-").first.flatMap({ CGWindowID($0) }),
                      !alive.contains(wid) else { return false }
                try? fm.removeItem(at: f)
                return true
            }
            guard files.count > maxFiles else { return }
            func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
            for f in files.sorted(by: { date($0) < date($1) }).prefix(files.count - maxFiles) { try? fm.removeItem(at: f) }
        }
    }
}

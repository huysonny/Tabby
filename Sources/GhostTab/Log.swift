import Foundation

/// Ghi log ra ~/Library/Application Support/GhostTab/debug.log để dễ chẩn đoán.
enum Log {
    private static let url = Paths.supportDir.appendingPathComponent("debug.log")
    private static let queue = DispatchQueue(label: "ghosttab.log")

    static func write(_ message: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        queue.async {
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
            } else {
                try? line.data(using: .utf8)!.write(to: url)
            }
        }
    }
}

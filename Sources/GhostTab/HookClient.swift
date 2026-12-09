import Foundation

/// Chế độ `GhostTab --hook`: Claude Code gọi lệnh này cho mỗi sự kiện hook.
/// Chuyển nguyên JSON stdin sang app qua socket rồi in câu trả lời (nếu có) ra stdout.
/// Nếu app không chạy thì thoát im lặng để Claude Code xử lý như bình thường.
enum HookClient {
    static func run() {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }
        defer { close(fd) }

        var addr = sockaddr_un.make(path: Paths.socket)
        let connected = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { return }

        // Không chờ quá timeout của hook (120s) để Claude không báo lỗi
        var tv = timeval(tv_sec: 115, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        input.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let n = write(fd, raw.baseAddress! + offset, raw.count - offset)
                if n <= 0 { break }
                offset += n
            }
        }
        shutdown(fd, SHUT_WR)

        var out = Data()
        var buf = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = read(fd, &buf, buf.count)
            if n <= 0 { break }
            out.append(buf, count: n)
        }
        if !out.isEmpty { FileHandle.standardOutput.write(out) }
    }
}

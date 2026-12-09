import Foundation

/// Unix socket server: mỗi kết nối là một lần Claude Code gọi hook.
/// Client gửi JSON của hook rồi đóng chiều ghi; server trả về chuỗi JSON (có thể rỗng) để hook in ra stdout.
final class AgentSocketServer {
    typealias Handler = (_ payload: Data, _ reply: @escaping (String) -> Void) -> Void

    private let path: String
    private let handler: Handler
    private var fd: Int32 = -1

    init(path: String, handler: @escaping Handler) {
        self.path = path
        self.handler = handler
    }

    func start() {
        unlink(path)
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }
        var addr = sockaddr_un.make(path: path)
        let ok = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard ok == 0, listen(fd, 16) == 0 else {
            Log.write("GhostTab: không mở được socket \(path): \(String(cString: strerror(errno)))")
            close(fd); fd = -1
            return
        }
        chmod(path, 0o600)
        let listenFD = fd
        Thread.detachNewThread { [weak self] in
            while true {
                let client = accept(listenFD, nil, nil)
                if client < 0 { if errno == EINTR { continue } else { break } }
                Thread.detachNewThread { self?.serve(client) }
            }
        }
    }

    func stop() {
        if fd >= 0 { close(fd); fd = -1 }
        unlink(path)
    }

    private func serve(_ client: Int32) {
        let data = readAll(client)
        let done = DispatchSemaphore(value: 0)
        var response = ""
        DispatchQueue.main.async {
            self.handler(data) { reply in
                response = reply
                done.signal()
            }
        }
        done.wait()
        response.withCString { ptr in _ = write(client, ptr, strlen(ptr)) }
        close(client)
    }

    private func readAll(_ fd: Int32) -> Data {
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = read(fd, &buf, buf.count)
            if n <= 0 { break }
            data.append(buf, count: n)
        }
        return data
    }
}

extension sockaddr_un {
    static func make(path: String) -> sockaddr_un {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8.prefix(103))
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in bytes.enumerated() { raw[i] = b }
            raw[bytes.count] = 0
        }
        return addr
    }
}

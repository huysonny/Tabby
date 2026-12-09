import AppKit
import Combine

struct ClipItem: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, image, file }
    var id = UUID()
    var kind: Kind
    var text: String?          // text, hoặc đường dẫn file
    var imageFile: String?     // tên file PNG trong Paths.clipboardImages
    var appName: String?
    var date = Date()
    var pinned = false

    var preview: String {
        switch kind {
        case .text: return text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        case .image: return "Ảnh"
        case .file: return text.map { ($0 as NSString).lastPathComponent } ?? "File"
        }
    }
}

/// Lịch sử clipboard: theo dõi NSPasteboard, lưu text/ảnh/file xuống Application Support.
final class ClipboardStore: ObservableObject {
    static let shared = ClipboardStore()

    @Published private(set) var items: [ClipItem] = []
    private var lastChange = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var ignoreNextChange = false

    private init() { load() }

    func start() {
        guard timer == nil else { return }
        lastChange = NSPasteboard.general.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        if ignoreNextChange { ignoreNextChange = false; return }

        let types = pb.types ?? []
        // Bỏ qua mật khẩu từ password manager
        if types.contains(where: { $0.rawValue == "org.nspasteboard.ConcealedType" || $0.rawValue == "org.nspasteboard.TransientType" }) { return }
        let appName = NSWorkspace.shared.frontmostApplication?.localizedName

        if let url = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first {
            add(ClipItem(kind: .file, text: url.path, appName: appName))
        } else if let data = pb.data(forType: .png) ?? pb.data(forType: .tiff), let image = NSImage(data: data) {
            let name = UUID().uuidString + ".png"
            guard let png = image.pngData() else { return }
            try? png.write(to: Paths.clipboardImages.appendingPathComponent(name))
            add(ClipItem(kind: .image, imageFile: name, appName: appName))
        } else if let text = pb.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            add(ClipItem(kind: .text, text: text, appName: appName))
        }
    }

    private func add(_ item: ClipItem) {
        var item = item
        if item.kind != .image, let i = items.firstIndex(where: { $0.kind == item.kind && $0.text == item.text }) {
            item.pinned = items[i].pinned
            items.remove(at: i)
        }
        items.insert(item, at: 0)
        trim()
        save()
    }

    private func trim() {
        let limit = max(20, Settings.shared.clipboardLimit)
        while items.filter({ !$0.pinned }).count > limit, let i = items.lastIndex(where: { !$0.pinned }) {
            deleteFile(of: items[i])
            items.remove(at: i)
        }
    }

    func togglePin(_ item: ClipItem) {
        guard let i = items.firstIndex(of: item) else { return }
        items[i].pinned.toggle()
        save()
    }

    func delete(_ item: ClipItem) {
        deleteFile(of: item)
        items.removeAll { $0.id == item.id }
        save()
    }

    func clearUnpinned() {
        items.filter { !$0.pinned }.forEach(deleteFile)
        items.removeAll { !$0.pinned }
        save()
    }

    func image(for item: ClipItem) -> NSImage? {
        guard let f = item.imageFile else { return nil }
        return NSImage(contentsOf: Paths.clipboardImages.appendingPathComponent(f))
    }

    /// Đưa item trở lại clipboard (và đẩy nó lên đầu danh sách).
    func copyToPasteboard(_ item: ClipItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .text: pb.setString(item.text ?? "", forType: .string)
        case .file: if let p = item.text { pb.writeObjects([URL(fileURLWithPath: p) as NSURL]) }
        case .image: if let img = image(for: item) { pb.writeObjects([img]) }
        }
        ignoreNextChange = true
        if let i = items.firstIndex(of: item) {
            let moved = items.remove(at: i)
            items.insert(moved, at: 0)
            save()
        }
    }

    private func deleteFile(of item: ClipItem) {
        if let f = item.imageFile { try? FileManager.default.removeItem(at: Paths.clipboardImages.appendingPathComponent(f)) }
    }

    private func load() {
        guard let data = try? Data(contentsOf: Paths.clipboardIndex),
              let decoded = try? JSONDecoder().decode([ClipItem].self, from: data) else { return }
        items = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { try? data.write(to: Paths.clipboardIndex, options: .atomic) }
    }
}

extension NSImage {
    func pngData() -> Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

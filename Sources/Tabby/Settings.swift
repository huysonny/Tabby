import Foundation
import Combine
import ServiceManagement

/// Cài đặt của app, lưu trong UserDefaults.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var switcherEnabled: Bool { didSet { d.set(switcherEnabled, forKey: "switcherEnabled") } }
    /// Phím giữ để chuyển cửa sổ: "option" (⌥Tab) hoặc "command" (⌘Tab, thay trình chuyển app mặc định của macOS)
    @Published var switcherModifier: String { didSet { d.set(switcherModifier, forKey: "switcherModifier") } }
    @Published var switcherThumbnails: Bool { didSet { d.set(switcherThumbnails, forKey: "switcherThumbnails") } }

    @Published var clipboardShortcut: Shortcut { didSet { save(clipboardShortcut, "clipboardShortcut") } }
    @Published var notchShortcut: Shortcut { didSet { save(notchShortcut, "notchShortcut") } }
    /// Đang ghi phím tắt trong Cài đặt → tạm tắt các phím tắt toàn cục
    @Published var recordingShortcut = false

    private func save(_ s: Shortcut, _ key: String) { d.set(try? JSONEncoder().encode(s), forKey: key) }
    private static func load(_ d: UserDefaults, _ key: String, _ def: Shortcut) -> Shortcut {
        d.data(forKey: key).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? def
    }

    @Published var clipboardEnabled: Bool { didSet { d.set(clipboardEnabled, forKey: "clipboardEnabled") } }
    @Published var clipboardLimit: Int { didSet { d.set(clipboardLimit, forKey: "clipboardLimit") } }
    /// Bundle id các app không lưu clipboard
    @Published var clipboardIgnoredApps: [String] { didSet { d.set(clipboardIgnoredApps, forKey: "clipboardIgnoredApps") } }
    /// Chỉ lưu clipboard khi người dùng bấm ⌘C / ⌘X (hoặc chụp màn hình vào clipboard)
    @Published var clipboardOnlyCopyKeys: Bool { didSet { d.set(clipboardOnlyCopyKeys, forKey: "clipboardOnlyCopyKeys") } }
    @Published var clipboardAutoPaste: Bool { didSet { d.set(clipboardAutoPaste, forKey: "clipboardAutoPaste") } }

    @Published var smoothScrollEnabled: Bool { didSet { d.set(smoothScrollEnabled, forKey: "smoothScrollEnabled") } }
    @Published var scrollStep: Double { didSet { d.set(scrollStep, forKey: "scrollStep") } }
    @Published var scrollDurationMs: Double { didSet { d.set(scrollDurationMs, forKey: "scrollDurationMs") } }
    @Published var scrollReverse: Bool { didSet { d.set(scrollReverse, forKey: "scrollReverse") } }

    @Published var notchEnabled: Bool { didSet { d.set(notchEnabled, forKey: "notchEnabled") } }
    @Published var notchOpenOnHover: Bool { didSet { d.set(notchOpenOnHover, forKey: "notchOpenOnHover") } }
    @Published var notchOpenOnAsk: Bool { didSet { d.set(notchOpenOnAsk, forKey: "notchOpenOnAsk") } }
    @Published var unreadEnabled: Bool { didSet { d.set(unreadEnabled, forKey: "unreadEnabled") } }
    /// Tin chưa đọc trên tai thỏ thu gọn: "never" / "new" (chỉ nháy khi có tin mới) / "always"
    @Published var unreadCollapsed: String { didSet { d.set(unreadCollapsed, forKey: "unreadCollapsed") } }
    @Published var unreadChatOnly: Bool { didSet { d.set(unreadChatOnly, forKey: "unreadChatOnly") } }
    @Published var micIndicatorEnabled: Bool { didSet { d.set(micIndicatorEnabled, forKey: "micIndicatorEnabled") } }
    @Published var bluetoothEnabled: Bool { didSet { d.set(bluetoothEnabled, forKey: "bluetoothEnabled") } }
    @Published var snapHotkeys: Bool { didSet { d.set(snapHotkeys, forKey: "snapHotkeys") } }
    @Published var snapDrag: Bool { didSet { d.set(snapDrag, forKey: "snapDrag") } }
    @Published var showCPU: Bool { didSet { d.set(showCPU, forKey: "showCPU") } }
    @Published var showRAM: Bool { didSet { d.set(showRAM, forKey: "showRAM") } }
    @Published var showWeather: Bool { didSet { d.set(showWeather, forKey: "showWeather") } }
    @Published var weatherCity: String { didSet { d.set(weatherCity, forKey: "weatherCity") } }

    /// Mở cùng máy (Login Item của macOS)
    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                Log.write("mở cùng máy: lỗi \(error.localizedDescription)")
            }
        }
    }

    @Published var autoCheckUpdates: Bool { didSet { d.set(autoCheckUpdates, forKey: "autoCheckUpdates") } }
    @Published var notchShowClock: Bool { didSet { d.set(notchShowClock, forKey: "notchShowClock") } }
    @Published var notchHideInCapture: Bool { didSet { d.set(notchHideInCapture, forKey: "notchHideInCapture") } }
    @Published var approvalWaitSeconds: Int { didSet { d.set(approvalWaitSeconds, forKey: "approvalWaitSeconds") } }

    private init() {
        d.register(defaults: [
            "switcherEnabled": true,
            "switcherModifier": "option",
            "switcherThumbnails": true,
            "clipboardEnabled": true,
            "clipboardLimit": 300,
            "clipboardAutoPaste": true,
            "clipboardOnlyCopyKeys": true,
            "smoothScrollEnabled": true,
            "scrollStep": 90.0,
            "scrollDurationMs": 260.0,
            "scrollReverse": false,
            "notchEnabled": true,
            "notchOpenOnHover": true,
            "notchOpenOnAsk": true,
            "notchShowClock": true,
            "autoCheckUpdates": true,
            "snapHotkeys": true,
            "snapDrag": true,
            "showCPU": true,
            "showRAM": true,
            "showWeather": true,
            "weatherCity": "",
            "unreadEnabled": true,
            "unreadChatOnly": true,
            "unreadCollapsed": "new",
            "micIndicatorEnabled": true,
            "bluetoothEnabled": true,
            "notchHideInCapture": true,
            "approvalWaitSeconds": 90,
        ])
        switcherEnabled = d.bool(forKey: "switcherEnabled")
        switcherModifier = d.string(forKey: "switcherModifier") ?? "option"
        switcherThumbnails = d.bool(forKey: "switcherThumbnails")
        clipboardShortcut = Self.load(d, "clipboardShortcut", .clipboardDefault)
        notchShortcut = Self.load(d, "notchShortcut", .notchDefault)
        clipboardEnabled = d.bool(forKey: "clipboardEnabled")
        clipboardLimit = d.integer(forKey: "clipboardLimit")
        clipboardAutoPaste = d.bool(forKey: "clipboardAutoPaste")
        clipboardOnlyCopyKeys = d.bool(forKey: "clipboardOnlyCopyKeys")
        clipboardIgnoredApps = d.stringArray(forKey: "clipboardIgnoredApps") ?? []
        smoothScrollEnabled = d.bool(forKey: "smoothScrollEnabled")
        scrollStep = d.double(forKey: "scrollStep")
        scrollDurationMs = d.double(forKey: "scrollDurationMs")
        scrollReverse = d.bool(forKey: "scrollReverse")
        notchEnabled = d.bool(forKey: "notchEnabled")
        notchOpenOnHover = d.bool(forKey: "notchOpenOnHover")
        notchOpenOnAsk = d.bool(forKey: "notchOpenOnAsk")
        notchShowClock = d.bool(forKey: "notchShowClock")
        autoCheckUpdates = d.bool(forKey: "autoCheckUpdates")
        snapHotkeys = d.bool(forKey: "snapHotkeys")
        snapDrag = d.bool(forKey: "snapDrag")
        showCPU = d.bool(forKey: "showCPU")
        showRAM = d.bool(forKey: "showRAM")
        showWeather = d.bool(forKey: "showWeather")
        weatherCity = d.string(forKey: "weatherCity") ?? ""
        unreadEnabled = d.bool(forKey: "unreadEnabled")
        unreadChatOnly = d.bool(forKey: "unreadChatOnly")
        unreadCollapsed = d.string(forKey: "unreadCollapsed") ?? "new"
        micIndicatorEnabled = d.bool(forKey: "micIndicatorEnabled")
        bluetoothEnabled = d.bool(forKey: "bluetoothEnabled")
        notchHideInCapture = d.bool(forKey: "notchHideInCapture")
        approvalWaitSeconds = d.integer(forKey: "approvalWaitSeconds")
    }
}

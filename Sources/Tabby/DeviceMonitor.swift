import AppKit
import Combine
import CoreAudio
import ApplicationServices

/// Theo dõi: tin chưa đọc (badge trên Dock), app đang dùng micro, pin thiết bị Bluetooth.
final class DeviceMonitor: ObservableObject {
    static let shared = DeviceMonitor()

    struct AppBadge: Identifiable, Equatable {
        var id: String { bundleID }
        let bundleID: String
        let name: String
        let badge: String
        static func == (a: AppBadge, b: AppBadge) -> Bool { a.bundleID == b.bundleID && a.badge == b.badge }
    }

    struct MicApp: Identifiable, Equatable {
        var id: String { bundleID }
        let bundleID: String
        let name: String
    }

    struct BluetoothDevice: Identifiable, Equatable {
        struct Level: Equatable { let label: String; let percent: Int }
        var id: String { address.isEmpty ? name : address }
        let name: String
        let address: String
        let kind: String          // Headphones, Mouse, Keyboard…
        var levels: [Level]

        var minPercent: Int? { levels.map(\.percent).min() }
        var symbol: String {
            let k = kind.lowercased(), n = name.lowercased()
            if n.contains("airpods max") { return "airpodsmax" }
            if n.contains("airpods pro") { return "airpodspro" }
            if n.contains("airpods") { return "airpods" }
            if k.contains("headphone") || k.contains("headset") || n.contains("buds") { return "headphones" }
            if k.contains("mouse") || n.contains("mouse") { return "magicmouse.fill" }
            if k.contains("keyboard") || n.contains("keyboard") { return "keyboard.fill" }
            if n.contains("trackpad") { return "rectangle.and.hand.point.up.left.fill" }
            if k.contains("gamepad") || n.contains("controller") { return "gamecontroller.fill" }
            if k.contains("speaker") { return "hifispeaker.fill" }
            return "dot.radiowaves.left.and.right"
        }
    }

    @Published private(set) var badges: [AppBadge] = []
    @Published private(set) var micApps: [MicApp] = []
    @Published private(set) var bluetooth: [BluetoothDevice] = []
    /// Tin mới vừa đến (app + số tin tăng thêm), hiện nhanh trên tai thỏ vài giây
    @Published private(set) var newMessage: (bundleID: String, added: Int)?
    private var lastCounts: [String: Int] = [:]
    private var newMessageWork: DispatchWorkItem?

    /// Thiết bị vừa kết nối (hiện nhanh trên tai thỏ vài giây)
    @Published private(set) var justConnected: BluetoothDevice?

    private var fastTimer: Timer?
    private var btTimer: Timer?
    private let queue = DispatchQueue(label: "tabby.devices")
    private var knownConnected: Set<String> = []
    private var firstBluetoothScan = true

    /// App chat phổ biến (mặc định chỉ hiện badge của các app này)
    static let chatApps: Set<String> = [
        "com.vng.zalo", "com.facebook.archon", "com.tinyspeck.slackmacgap", "com.microsoft.teams2", "com.microsoft.teams",
        "ru.keepcoder.Telegram", "org.telegram.desktop", "com.hnc.Discord", "com.apple.mail", "com.apple.MobileSMS",
        "net.whatsapp.WhatsApp", "desktop.WhatsApp", "com.skype.skype", "com.microsoft.Outlook", "com.readdle.smartemail-Mac",
        "jp.naver.line.mac", "com.viber.osx", "com.electron.lark", "com.bytedance.lark.Feishu", "com.apple.FaceTime",
        "us.zoom.xos", "com.google.Chrome.app.Default-mail", "com.messenger.Messenger",
    ]

    static func icon(for bundleID: String) -> NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSImage(systemSymbolName: "app.fill", accessibilityDescription: nil) ?? NSImage()
    }

    func start() {
        guard fastTimer == nil else { return }
        pollFast()
        pollBluetooth()
        fastTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.pollFast() }
        btTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.pollBluetooth() }
    }

    func stop() {
        fastTimer?.invalidate(); fastTimer = nil
        btTimer?.invalidate(); btTimer = nil
    }

    func open(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    // MARK: - Badge + micro (2 giây / lần)

    private var fastPolls = 0

    private func pollFast() {
        fastPolls += 1
        let s = Settings.shared
        let newBadges = s.unreadEnabled && Permissions.accessibility ? Self.readDockBadges(chatOnly: s.unreadChatOnly) : []
        detectNewMessages(newBadges)
        if newBadges != badges {
            badges = newBadges
            Log.write("thiết bị: badge \(newBadges.map { "\($0.name)=\($0.badge)" })")
        }
        let mic = s.micIndicatorEnabled ? Self.appsUsingMicrophone() : []
        if mic != micApps {
            micApps = mic
            Log.write("thiết bị: mic \(mic.map(\.name))")
        }
    }

    private func detectNewMessages(_ list: [AppBadge]) {
        var counts: [String: Int] = [:]
        for b in list { counts[b.bundleID] = Int(b.badge) ?? 1 }
        defer { lastCounts = counts }
        // Lần đọc đầu tiên chỉ ghi nhận, không báo
        guard fastPolls > 1 else { return }
        guard let (bid, added) = counts.compactMap({ k, v -> (String, Int)? in
            let diff = v - (lastCounts[k] ?? 0)
            return diff > 0 ? (k, diff) : nil
        }).max(by: { $0.1 < $1.1 }) else { return }
        newMessage = (bid, added)
        newMessageWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.newMessage = nil }
        newMessageWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
    }

    /// Đọc badge đỏ của các app trên Dock qua Accessibility.
    static func readDockBadges(chatOnly: Bool) -> [AppBadge] {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return [] }
        let dockEl = AXUIElementCreateApplication(dock.processIdentifier)
        var result: [AppBadge] = []
        for list in children(of: dockEl) where role(of: list) == "AXList" {
            for item in children(of: list) {
                var badgeV: CFTypeRef?
                guard AXUIElementCopyAttributeValue(item, "AXStatusLabel" as CFString, &badgeV) == .success,
                      let badge = badgeV as? String, !badge.isEmpty else { continue }
                var urlV: CFTypeRef?
                AXUIElementCopyAttributeValue(item, kAXURLAttribute as CFString, &urlV)
                guard let url = (urlV as? URL) ?? (urlV as? NSURL) as URL?,
                      let bundleID = Bundle(url: url)?.bundleIdentifier else { continue }
                if chatOnly && !chatApps.contains(bundleID) { continue }
                var titleV: CFTypeRef?
                AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &titleV)
                result.append(AppBadge(bundleID: bundleID, name: (titleV as? String) ?? bundleID, badge: badge))
            }
        }
        return result
    }

    private static func children(of el: AXUIElement) -> [AXUIElement] {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &v)
        return v as? [AXUIElement] ?? []
    }

    private static func role(of el: AXUIElement) -> String? {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &v)
        return v as? String
    }

    /// App đang thu âm từ micro (CoreAudio, macOS 14.2+). Tiến trình phụ (helper) được quy về app chính.
    static func appsUsingMicrophone() -> [MicApp] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }

        let regular = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let myPid = ProcessInfo.processInfo.processIdentifier
        var result: [MicApp] = []
        for id in ids {
            var running: UInt32 = 0
            var rSize = UInt32(MemoryLayout<UInt32>.size)
            var rAddr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningInput,
                                                   mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(id, &rAddr, 0, nil, &rSize, &running) == noErr, running != 0 else { continue }

            var pid: pid_t = 0
            var pSize = UInt32(MemoryLayout<pid_t>.size)
            var pAddr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyPID,
                                                   mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectGetPropertyData(id, &pAddr, 0, nil, &pSize, &pid)
            if pid == myPid { continue }

            var bundle: Unmanaged<CFString>?
            var bSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var bAddr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID,
                                                   mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectGetPropertyData(id, &bAddr, 0, nil, &bSize, &bundle)
            let bid = bundle?.takeRetainedValue() as String? ?? ""

            // Quy tiến trình về app chính: đúng PID, hoặc bundle id của helper bắt đầu bằng bundle id app
            var app = regular.first { $0.processIdentifier == pid }
            if app == nil, !bid.isEmpty {
                app = regular.first { a in
                    guard let b = a.bundleIdentifier else { return false }
                    return bid.hasPrefix(b + ".") || (bid.hasPrefix("com.apple.WebKit") && b == "com.apple.Safari")
                }
            }
            guard let app, let appBid = app.bundleIdentifier, !result.contains(where: { $0.bundleID == appBid }) else { continue }
            result.append(MicApp(bundleID: appBid, name: app.localizedName ?? appBid))
        }
        return result
    }

    // MARK: - Pin Bluetooth (20 giây / lần)

    private func pollBluetooth() {
        guard Settings.shared.bluetoothEnabled else {
            if !bluetooth.isEmpty { bluetooth = [] }
            return
        }
        queue.async {
            let devices = Self.readBluetooth()
            DispatchQueue.main.async { self.apply(devices) }
        }
    }

    private func apply(_ devices: [BluetoothDevice]) {
        let ids = Set(devices.map(\.id))
        if !firstBluetoothScan, let fresh = devices.first(where: { !knownConnected.contains($0.id) && !$0.levels.isEmpty }) {
            justConnected = fresh
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                if self?.justConnected == fresh { self?.justConnected = nil }
            }
        }
        firstBluetoothScan = false
        knownConnected = ids
        if devices != bluetooth {
            bluetooth = devices
            Log.write("thiết bị: bluetooth \(devices.map { "\($0.name) \($0.levels.map { "\($0.label)\($0.percent)%" })" })")
        }
    }

    /// Kiểm tra lại sớm (vd. vừa mở tai thỏ) thay vì đợi 20 giây.
    func refreshBluetoothSoon() { pollBluetooth() }

    static func readBluetooth() -> [BluetoothDevice] {
        var devices: [BluetoothDevice] = []

        // 1. system_profiler: AirPods (trái / phải / hộp), chuột, bàn phím Apple…
        if let data = run("/usr/sbin/system_profiler", ["-json", "SPBluetoothDataType"]),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for ctl in json["SPBluetoothDataType"] as? [[String: Any]] ?? [] {
                for entry in ctl["device_connected"] as? [[String: Any]] ?? [] {
                    for (name, value) in entry {
                        guard let info = value as? [String: Any] else { continue }
                        var levels: [BluetoothDevice.Level] = []
                        for (key, label) in [("device_batteryLevelLeft", "L"), ("device_batteryLevelRight", "R"),
                                             ("device_batteryLevelCase", "Hộp"), ("device_batteryLevelMain", "")] {
                            if let p = percent(info[key]) { levels.append(.init(label: label, percent: p)) }
                        }
                        devices.append(BluetoothDevice(name: name, address: info["device_address"] as? String ?? "",
                                                       kind: info["device_minorType"] as? String ?? "", levels: levels))
                    }
                }
            }
        }

        // 2. ioreg: thiết bị HID báo BatteryPercent (Magic Mouse/Keyboard/Trackpad, một số chuột / tay cầm khác)
        if let data = run("/usr/sbin/ioreg", ["-r", "-l", "-k", "BatteryPercent"]), let text = String(data: data, encoding: .utf8) {
            var product: String?
            for line in text.components(separatedBy: "\n") {
                if line.contains("+-o ") { product = nil }
                if let r = line.range(of: "\"Product\" = \"") {
                    product = String(line[r.upperBound...].prefix { $0 != "\"" })
                }
                if let r = line.range(of: "\"BatteryPercent\" = "), let name = product,
                   let p = Int(line[r.upperBound...].prefix { $0.isNumber }) {
                    if let i = devices.firstIndex(where: { $0.name == name }) {
                        if devices[i].levels.isEmpty { devices[i].levels = [.init(label: "", percent: p)] }
                    } else {
                        devices.append(BluetoothDevice(name: name, address: "", kind: name, levels: [.init(label: "", percent: p)]))
                    }
                }
            }
        }
        return devices
    }

    private static func percent(_ any: Any?) -> Int? {
        guard let s = any as? String else { return (any as? Int) }
        return Int(s.filter(\.isNumber))
    }

    private static func run(_ path: String, _ args: [String]) -> Data? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return data
    }
}

extension DeviceMonitor {
    /// Có gì cần hiện trên tai thỏ thu gọn không
    var hasIndicators: Bool { showsUnreadCollapsed || !micApps.isEmpty || justConnected != nil }

    /// Có hiện tin chưa đọc trên tai thỏ thu gọn không (theo Cài đặt)
    var showsUnreadCollapsed: Bool {
        switch Settings.shared.unreadCollapsed {
        case "always": return !badges.isEmpty
        case "new": return newMessage != nil
        default: return false
        }
    }

    var totalUnread: Int { badges.reduce(0) { $0 + (Int($1.badge) ?? 1) } }
}

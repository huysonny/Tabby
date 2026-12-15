import AppKit
import ApplicationServices
import ScreenCaptureKit
import SwiftUI

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

enum SwitcherAction { case closeWindow, minimize, quit, forceQuit }

struct SwitchableWindow: Identifiable {
    let id: CGWindowID
    let pid: pid_t
    let title: String
    let appName: String
    let icon: NSImage
    let isMinimized: Bool
    let axWindow: AXUIElement?
}

final class SwitcherModel: ObservableObject {
    @Published var windows: [SwitchableWindow] = []
    @Published var selected = 0
    @Published var thumbnails: [CGWindowID: NSImage] = [:]
    @Published var needsScreenPermission = false
    /// Tỉ lệ ô (1 = 280×214) và số cột — tính sao cho bảng vừa cả chiều ngang lẫn chiều cao màn hình
    @Published var scale: CGFloat = 1
    @Published var columns = 1
}

/// Trình chuyển cửa sổ kiểu AltTab: giữ ⌥ và nhấn Tab (⇧ để lùi), thả ⌥ để chuyển, Esc để huỷ.
final class WindowSwitcher {
    private let model = SwitcherModel()
    private var panel: NSPanel?
    private var tap: CFMachPort?
    private var isShowing = false
    private var captureTask: Task<Void, Never>?
    private var refreshTimer: Timer?
    /// Ảnh chụp gần nhất của từng cửa sổ, để cửa sổ đã minimize vẫn có ảnh (macOS không chụp được cửa sổ đã minimize).
    static var thumbnailCache: [CGWindowID: NSImage] = [:]
    /// Số lần chụp lỗi liên tiếp. Cửa sổ chặn chụp màn hình (app bảo mật, video có bản quyền…) lỗi mãi → thôi thử.
    static var captureFailures: [CGWindowID: Int] = [:]
    private var focusTimer: Timer?

    private let kTab: Int64 = 48, kEsc: Int64 = 53, kReturn: Int64 = 36
    private let kLeft: Int64 = 123, kRight: Int64 = 124
    private let kW: Int64 = 13, kM: Int64 = 46, kQ: Int64 = 12, kF: Int64 = 3

    func start() {
        guard tap == nil else { return }
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(mask),
                                          callback: { _, type, event, refcon in
            let me = Unmanaged<WindowSwitcher>.fromOpaque(refcon!).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }, userInfo: refcon) else {
            Log.write("Tabby: không tạo được event tap cho switcher (thiếu quyền Accessibility?)")
            return
        }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        // Chụp nền định kỳ để luôn có ảnh mới nhất trước khi cửa sổ bị minimize
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refreshCache() }
        // Mỗi lần chuyển app / mở cửa sổ mới → chụp lại sau một nhịp để cửa sổ kịp vẽ xong
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleRefresh(after: 0.6)
        }
        // Cứ 5 giây chụp riêng cửa sổ đang dùng (1 ảnh): minimize lúc nào cũng đã có ảnh gần nhất
        focusTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.captureFocusedWindow() }
        refreshCache()
        Self.pruneDeadThumbnails()
    }

    private func captureFocusedWindow() {
        guard !isShowing, Settings.shared.switcherThumbnails, Permissions.screenRecording,
              let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let win = WindowSnapper.focusedWindow() else { return }
        var wid: CGWindowID = 0
        guard _AXUIElementGetWindow(win, &wid) == .success, wid != 0 else { return }
        let w = SwitchableWindow(id: wid, pid: app.processIdentifier, title: "", appName: app.localizedName ?? "",
                                 icon: NSImage(), isMinimized: false, axWindow: nil)
        Task { await Self.captureThumbnails(for: [w], into: nil) }
    }

    private static func pruneDeadThumbnails() {
        let alive = Set((CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? [])
            .compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
        thumbnailCache = thumbnailCache.filter { alive.contains($0.key) }
        captureFailures = captureFailures.filter { alive.contains($0.key) }
    }

    private var activationObserver: Any?
    private var pendingRefresh: DispatchWorkItem?
    private var refreshing = false

    private func scheduleRefresh(after delay: Double) {
        pendingRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refreshCache() }
        pendingRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func refreshCache() {
        guard !isShowing, !refreshing, Settings.shared.switcherThumbnails, Permissions.screenRecording else { return }
        refreshing = true
        let windows = Self.listWindows().filter { !$0.isMinimized }
        Task {
            await Self.captureThumbnails(for: windows, into: nil)
            await MainActor.run { self.refreshing = false }
        }
    }

    func stop() {
        refreshTimer?.invalidate(); refreshTimer = nil
        focusTimer?.invalidate(); focusTimer = nil
        if let o = activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        activationObserver = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        tap = nil
        hide()
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard Settings.shared.switcherEnabled else { return Unmanaged.passUnretained(event) }
        let flags = event.flags
        let useCommand = Settings.shared.switcherModifier == "command"
        let modifier: CGEventFlags = useCommand ? .maskCommand : .maskAlternate
        let other: CGEventFlags = useCommand ? .maskAlternate : .maskCommand
        let held = flags.contains(modifier)

        if type == .flagsChanged {
            if isShowing && !held { commit() }
            return Unmanaged.passUnretained(event)
        }

        let key = event.getIntegerValueField(.keyboardEventKeycode)
        let onlyModifier = held && !flags.contains(other) && !flags.contains(.maskControl)
        if key == kTab && onlyModifier {
            let back = flags.contains(.maskShift)
            if isShowing { move(back ? -1 : 1) } else { show(backwards: back) }
            return nil
        }
        if isShowing {
            switch key {
            case kEsc: hide(); return nil
            case kReturn: commit(); return nil
            case kLeft: move(-1); return nil
            case kRight: move(1); return nil
            case kW: perform(.closeWindow, index: model.selected); return nil
            case kM: perform(.minimize, index: model.selected); return nil
            case kQ: perform(.quit, index: model.selected); return nil
            case kF: perform(.forceQuit, index: model.selected); return nil
            default: return Unmanaged.passUnretained(event)
            }
        }
        return Unmanaged.passUnretained(event)
    }

    // MARK: - Hiển thị

    private func show(backwards: Bool) {
        let windows = Self.listWindows()
        guard !windows.isEmpty else { return }
        model.windows = windows
        // Bỏ ảnh của các cửa sổ đã đóng
        Self.pruneDeadThumbnails()
        model.thumbnails = Self.thumbnailCache
        model.needsScreenPermission = Settings.shared.switcherThumbnails && !Permissions.screenRecording
        // Cửa sổ đầu tiên là cửa sổ đang focus, nên Tab lần đầu nhảy sang cửa sổ thứ hai.
        model.selected = windows.count > 1 ? (backwards ? windows.count - 1 : 1) : 0
        isShowing = true

        let panel = self.panel ?? makePanel()
        self.panel = panel
        layoutPanel(panel)
        panel.orderFrontRegardless()

        Log.write("switcher: \(windows.count) cửa sổ [\(windows.map(\.appName).joined(separator: ", "))], screenRecording=\(Permissions.screenRecording)")
        if Settings.shared.switcherThumbnails && Permissions.screenRecording {
            captureTask?.cancel()
            captureTask = Task { [model] in
                await Self.captureThumbnails(for: windows, into: model)
                await MainActor.run {
                    let missing = windows.filter { model.thumbnails[$0.id] == nil }
                    if !missing.isEmpty {
                        Log.write("switcher: chưa có ảnh cho \(missing.map { "\($0.appName)\($0.isMinimized ? " (minimize)" : "")" }.joined(separator: ", "))")
                    }
                }
            }
        }
    }

    private func move(_ delta: Int) {
        let n = model.windows.count
        guard n > 0 else { return }
        model.selected = (model.selected + delta + n) % n
    }

    /// Thao tác trên cửa sổ đang chọn mà không đóng switcher.
    func perform(_ action: SwitcherAction, index: Int) {
        guard model.windows.indices.contains(index) else { return }
        let w = model.windows[index]
        let app = NSRunningApplication(processIdentifier: w.pid)
        switch action {
        case .closeWindow:
            if let el = w.axWindow {
                var btn: CFTypeRef?
                if AXUIElementCopyAttributeValue(el, kAXCloseButtonAttribute as CFString, &btn) == .success, let btn {
                    AXUIElementPerformAction(btn as! AXUIElement, kAXPressAction as CFString)
                }
            }
            model.windows.remove(at: index)
        case .minimize:
            if let el = w.axWindow {
                AXUIElementSetAttributeValue(el, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
                model.windows[index] = SwitchableWindow(id: w.id, pid: w.pid, title: w.title, appName: w.appName,
                                                        icon: w.icon, isMinimized: true, axWindow: w.axWindow)
            }
        case .quit, .forceQuit:
            if action == .quit { app?.terminate() } else { app?.forceTerminate() }
            model.windows.removeAll { $0.pid == w.pid }
            Log.write("switcher: \(action == .quit ? "thoát" : "buộc thoát") \(w.appName)")
        }
        if model.windows.isEmpty { hide(); return }
        model.selected = min(model.selected, model.windows.count - 1)
        if let panel { layoutPanel(panel) }
    }

    func select(index: Int) {
        model.selected = index
        commit()
    }

    private func commit() {
        guard isShowing else { return }
        let target = model.windows.indices.contains(model.selected) ? model.windows[model.selected] : nil
        hide()
        // Ẩn bảng ngay trên màn hình, không đợi app đích phản hồi
        CATransaction.flush()
        if let target { Self.focus(target) }
    }

    private func hide() {
        isShowing = false
        captureTask?.cancel()
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = NSHostingView(rootView: SwitcherView(model: model, onPick: { [weak self] i in self?.select(index: i) },
                                                             onAction: { [weak self] a, i in self?.perform(a, index: i) }))
        return panel
    }

    private func layoutPanel(_ panel: NSPanel) {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main!
        let v = screen.visibleFrame
        let layout = SwitcherView.layout(for: model.windows.count, maxWidth: v.width * 0.92, maxHeight: v.height * 0.92)
        model.scale = layout.scale
        model.columns = layout.columns
        let size = layout.size
        // Căn giữa vùng dùng được (trừ thanh menu, Dock)
        let frame = NSRect(x: v.midX - size.width / 2, y: v.midY - size.height / 2, width: size.width, height: size.height)
        panel.setFrame(frame, display: true)
    }

    // MARK: - Lấy danh sách cửa sổ

    static func listWindows() -> [SwitchableWindow] {
        let myPid = ProcessInfo.processInfo.processIdentifier
        var result: [SwitchableWindow] = []
        var seen = Set<CGWindowID>()
        var axCache: [pid_t: [CGWindowID: (AXUIElement, Bool)]] = [:]
        // Cửa sổ AX không lấy được CGWindowID (vd. app Java như JetBrains Rider) → khớp theo khung
        var unmapped: [pid_t: [(AXUIElement, CGRect)]] = [:]
        var axCount: [pid_t: Int] = [:]
        var ignored = Set<CGWindowID>()   // cửa sổ phụ (thanh tìm kiếm, popup…) do AX báo

        func axWindows(for pid: pid_t) -> [CGWindowID: (AXUIElement, Bool)] {
            if let cached = axCache[pid] { return cached }
            var map: [CGWindowID: (AXUIElement, Bool)] = [:]
            let appEl = AXUIElementCreateApplication(pid)
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &value) == .success,
               let list = value as? [AXUIElement] {
                axCount[pid] = list.count
                for w in list {
                    var wid: CGWindowID = 0
                    guard _AXUIElementGetWindow(w, &wid) == .success, wid != 0 else {
                        if let f = axFrame(w) { unmapped[pid, default: []].append((w, f)) }
                        continue
                    }
                    // Chỉ cửa sổ thường / hộp thoại: bỏ thanh tìm kiếm (Ctrl+F của Chrome), popup, cửa sổ nổi…
                    guard isMainWindow(w) else { ignored.insert(wid); continue }
                    var min: CFTypeRef?
                    AXUIElementCopyAttributeValue(w, kAXMinimizedAttribute as CFString, &min)
                    map[wid] = (w, (min as? Bool) ?? false)
                }
            }
            axCache[pid] = map
            return map
        }

        // 1. Cửa sổ đang hiển thị, theo thứ tự z (trước -> sau)
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for w in info {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let wid = w[kCGWindowNumber as String] as? CGWindowID,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != myPid,
                  let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
                  let bounds = w[kCGWindowBounds as String] as? [String: CGFloat],
                  (bounds["Width"] ?? 0) > 60, (bounds["Height"] ?? 0) > 60,
                  ((w[kCGWindowAlpha as String] as? Double) ?? 1) > 0
            else { continue }
            var ax = axWindows(for: pid)[wid]
            if ignored.contains(wid) { continue }
            if ax == nil {
                let frame = CGRect(x: bounds["X"] ?? 0, y: bounds["Y"] ?? 0, width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0)
                if let i = unmapped[pid]?.firstIndex(where: { abs($0.1.minX - frame.minX) < 4 && abs($0.1.minY - frame.minY) < 4
                                                            && abs($0.1.width - frame.width) < 4 && abs($0.1.height - frame.height) < 4 }) {
                    ax = (unmapped[pid]![i].0, false)
                    unmapped[pid]!.remove(at: i)
                }
            }
            // Bỏ các cửa sổ "ma" (popover, overlay...): app có cửa sổ AX nhưng không cái nào khớp.
            // App không cho tra AX (0 cửa sổ) thì vẫn giữ lại.
            if Permissions.accessibility && ax == nil && (axCount[pid] ?? 0) > 0 && (unmapped[pid]?.isEmpty ?? true) { continue }
            let title = (w[kCGWindowName as String] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? axTitle(ax?.0) ?? app.localizedName ?? ""
            result.append(SwitchableWindow(id: wid, pid: pid, title: title, appName: app.localizedName ?? "",
                                           icon: app.icon ?? NSImage(), isMinimized: false, axWindow: ax?.0))
            seen.insert(wid)
        }

        // 2. Cửa sổ bị thu nhỏ (minimize) — đặt cuối danh sách
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != myPid {
            for (wid, (el, minimized)) in axWindows(for: app.processIdentifier) where minimized && !seen.contains(wid) {
                result.append(SwitchableWindow(id: wid, pid: app.processIdentifier, title: axTitle(el) ?? app.localizedName ?? "",
                                               appName: app.localizedName ?? "", icon: app.icon ?? NSImage(),
                                               isMinimized: true, axWindow: el))
            }
        }
        return result
    }

    /// Cửa sổ chính: subrole AXStandardWindow hoặc AXDialog. App không báo subrole (vd. một số app Java) thì vẫn giữ.
    private static func isMainWindow(_ el: AXUIElement) -> Bool {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSubroleAttribute as CFString, &v) == .success, let sub = v as? String else { return true }
        return sub == kAXStandardWindowSubrole || sub == kAXDialogSubrole
    }

    private static func axFrame(_ el: AXUIElement) -> CGRect? {
        var posV: CFTypeRef?, sizeV: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &posV) == .success,
              AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &sizeV) == .success,
              let posV, let sizeV else { return nil }
        var pos = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(posV as! AXValue, .cgPoint, &pos)
        AXValueGetValue(sizeV as! AXValue, .cgSize, &size)
        return CGRect(origin: pos, size: size)
    }

    private static func axTitle(_ el: AXUIElement?) -> String? {
        guard let el else { return nil }
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(el, kAXTitleAttribute as CFString, &v)
        return (v as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static let focusQueue = DispatchQueue(label: "tabby.switcher.focus", qos: .userInteractive)

    /// Đưa cửa sổ lên trước. Lệnh Accessibility gửi tới app đích có thể chậm (app Java, app đang bận)
    /// nên chạy ở luồng nền: không chặn giao diện, bàn phím hay event tap.
    static func focus(_ w: SwitchableWindow) {
        NSRunningApplication(processIdentifier: w.pid)?.activate()
        focusQueue.async {
            if let el = w.axWindow {
                if w.isMinimized { AXUIElementSetAttributeValue(el, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
                AXUIElementSetAttributeValue(el, kAXMainAttribute as CFString, kCFBooleanTrue)
                AXUIElementPerformAction(el, kAXRaiseAction as CFString)
            }
            let appEl = AXUIElementCreateApplication(w.pid)
            AXUIElementSetAttributeValue(appEl, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            if let el = w.axWindow {
                // Raise lần nữa sau khi app đã lên trước (một số app tự đưa cửa sổ khác lên khi được kích hoạt)
                Thread.sleep(forTimeInterval: 0.05)
                AXUIElementPerformAction(el, kAXRaiseAction as CFString)
            }
        }
    }

    // MARK: - Thumbnail bằng ScreenCaptureKit

    private static func captureThumbnails(for windows: [SwitchableWindow], into model: SwitcherModel?) async {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        } catch {
            Log.write("switcher: SCShareableContent lỗi: \(error.localizedDescription)")
            return
        }
        let byID = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { a, _ in a })
        await withTaskGroup(of: (CGWindowID, NSImage?).self) { group in
            for w in windows where !w.isMinimized && (captureFailures[w.id] ?? 0) < 2 {
                guard let scw = byID[w.id] else { continue }
                group.addTask {
                    let config = SCStreamConfiguration()
                    let scale = 2.0, maxW = 480.0
                    let ratio = min(1, maxW / max(scw.frame.width, 1))
                    config.width = Int(scw.frame.width * ratio * scale)
                    config.height = Int(scw.frame.height * ratio * scale)
                    config.showsCursor = false
                    let filter = SCContentFilter(desktopIndependentWindow: scw)
                    let cg: CGImage
                    do {
                        cg = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                    } catch {
                        let app = scw.owningApplication?.applicationName ?? w.appName
                        await MainActor.run {
                            let n = (captureFailures[w.id] ?? 0) + 1
                            captureFailures[w.id] = n
                            if n == 2 { Log.write("switcher: cửa sổ \(w.id) (\(app)) không cho chụp — thôi thử: \(error.localizedDescription)") }
                        }
                        return (w.id, nil)
                    }
                    await MainActor.run { captureFailures[w.id] = nil }
                    return (w.id, NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                }
            }
            for await (id, image) in group {
                guard let image, !Task.isCancelled else { continue }
                await MainActor.run {
                    thumbnailCache[id] = image
                    model?.thumbnails[id] = image
                }
            }
        }
    }
}

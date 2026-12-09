import AppKit
import ApplicationServices
import Carbon

/// Chia cửa sổ: phím tắt ⌃⌥ + phím, và kéo cửa sổ ra mép màn hình (có khung xem trước).
final class WindowSnapper {
    enum Action: String, CaseIterable {
        case leftHalf, rightHalf, topHalf, bottomHalf, maximize, center
        case topLeft, topRight, bottomLeft, bottomRight, restore

        /// (phím, nhãn hiển thị) — tất cả dùng chung ⌃⌥
        var key: (UInt32, String) {
            switch self {
            case .leftHalf: return (UInt32(kVK_LeftArrow), "←")
            case .rightHalf: return (UInt32(kVK_RightArrow), "→")
            case .topHalf: return (UInt32(kVK_UpArrow), "↑")
            case .bottomHalf: return (UInt32(kVK_DownArrow), "↓")
            case .maximize: return (UInt32(kVK_Return), "↩")
            case .center: return (UInt32(kVK_ANSI_C), "C")
            case .topLeft: return (UInt32(kVK_ANSI_U), "U")
            case .topRight: return (UInt32(kVK_ANSI_I), "I")
            case .bottomLeft: return (UInt32(kVK_ANSI_J), "J")
            case .bottomRight: return (UInt32(kVK_ANSI_K), "K")
            case .restore: return (UInt32(kVK_Delete), "⌫")
            }
        }

        var title: String {
            switch self {
            case .leftHalf: return "Nửa trái"
            case .rightHalf: return "Nửa phải"
            case .topHalf: return "Nửa trên"
            case .bottomHalf: return "Nửa dưới"
            case .maximize: return "Toàn màn hình"
            case .center: return "Căn giữa"
            case .topLeft: return "Góc trên trái"
            case .topRight: return "Góc trên phải"
            case .bottomLeft: return "Góc dưới trái"
            case .bottomRight: return "Góc dưới phải"
            case .restore: return "Khôi phục"
            }
        }

        /// Khung đích (toạ độ Cocoa) trong vùng làm việc của màn hình
        func frame(in v: NSRect, current: NSRect) -> NSRect? {
            let hw = (v.width / 2).rounded(), hh = (v.height / 2).rounded()
            switch self {
            case .leftHalf: return NSRect(x: v.minX, y: v.minY, width: hw, height: v.height)
            case .rightHalf: return NSRect(x: v.maxX - hw, y: v.minY, width: hw, height: v.height)
            case .topHalf: return NSRect(x: v.minX, y: v.maxY - hh, width: v.width, height: hh)
            case .bottomHalf: return NSRect(x: v.minX, y: v.minY, width: v.width, height: hh)
            case .maximize: return v
            case .center:
                let w = min(current.width, v.width), h = min(current.height, v.height)
                return NSRect(x: v.midX - w / 2, y: v.midY - h / 2, width: w, height: h)
            case .topLeft: return NSRect(x: v.minX, y: v.maxY - hh, width: hw, height: hh)
            case .topRight: return NSRect(x: v.maxX - hw, y: v.maxY - hh, width: hw, height: hh)
            case .bottomLeft: return NSRect(x: v.minX, y: v.minY, width: hw, height: hh)
            case .bottomRight: return NSRect(x: v.maxX - hw, y: v.minY, width: hw, height: hh)
            case .restore: return nil
            }
        }
    }

    private var hotKeys: [HotKey] = []
    private var monitors: [Any] = []
    private var restoreFrames: [String: NSRect] = [:]

    // Trạng thái kéo cửa sổ
    private var dragWindow: AXUIElement?
    private var dragStartPos: CGPoint?
    private var dragging = false
    private var dragZone: Action?
    private var lastDragCheck = Date.distantPast
    private let preview = SnapPreview()

    func apply(hotkeys: Bool, drag: Bool) {
        hotKeys = []
        if hotkeys {
            for a in Action.allCases {
                hotKeys.append(HotKey(keyCode: a.key.0, modifiers: UInt32(controlKey | optionKey)) { [weak self] in
                    self?.perform(a)
                })
            }
        }
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        if drag {
            if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in self?.mouseDown() }) { monitors.append(m) }
            if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged, handler: { [weak self] _ in self?.mouseDragged() }) { monitors.append(m) }
            if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] _ in self?.mouseUp() }) { monitors.append(m) }
        }
    }

    // MARK: - Phím tắt

    func perform(_ action: Action) {
        guard Permissions.accessibility, let win = Self.focusedWindow(), let current = Self.frame(of: win) else { return }
        let key = Self.windowKey(win)
        if action == .restore {
            if let old = restoreFrames[key] { Self.setFrame(old, of: win); restoreFrames[key] = nil }
            return
        }
        guard let screen = Self.screen(for: current), let target = action.frame(in: screen.visibleFrame, current: current) else { return }
        if restoreFrames[key] == nil { restoreFrames[key] = current }
        Self.setFrame(target, of: win)
    }

    // MARK: - Kéo ra mép

    private func mouseDown() {
        dragWindow = nil; dragging = false; dragZone = nil
        guard Permissions.accessibility else { return }
        let p = Self.axPoint(NSEvent.mouseLocation)
        var el: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(p.x), Float(p.y), &el) == .success, let el else { return }
        var pid: pid_t = 0
        AXUIElementGetPid(el, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return }
        var winV: CFTypeRef?
        let window: AXUIElement
        if AXUIElementCopyAttributeValue(el, kAXWindowAttribute as CFString, &winV) == .success, let w = winV {
            window = w as! AXUIElement
        } else if Self.role(of: el) == kAXWindowRole {
            window = el
        } else { return }
        dragWindow = window
        dragStartPos = Self.position(of: window)
    }

    private func mouseDragged() {
        guard let win = dragWindow else { return }
        // Đọc vị trí cửa sổ tối đa ~30 lần/giây
        guard Date().timeIntervalSince(lastDragCheck) > 0.033 else { return }
        lastDragCheck = Date()
        if !dragging {
            guard let start = dragStartPos, let now = Self.position(of: win),
                  abs(now.x - start.x) > 3 || abs(now.y - start.y) > 3 else { return }
            dragging = true // cửa sổ đang di chuyển theo chuột (không phải chọn chữ / resize)
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) else { return }
        let zone = Self.zone(for: mouse, in: screen.frame)
        if zone != dragZone {
            dragZone = zone
            if let zone, let cur = Self.frame(of: win), let target = zone.frame(in: screen.visibleFrame, current: cur) {
                preview.show(target)
            } else {
                preview.hide()
            }
        }
    }

    private func mouseUp() {
        defer { dragWindow = nil; dragging = false; dragZone = nil; preview.hide() }
        guard dragging, let win = dragWindow, let zone = dragZone,
              let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }),
              let cur = Self.frame(of: win), let target = zone.frame(in: screen.visibleFrame, current: cur) else { return }
        let key = Self.windowKey(win)
        if restoreFrames[key] == nil { restoreFrames[key] = cur }
        // Đợi hệ thống thả cửa sổ xong rồi mới đặt khung
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { Self.setFrame(target, of: win) }
    }

    /// Mép trái / phải → nửa màn hình, mép trên → toàn màn hình, gần góc → góc phần tư.
    private static func zone(for p: NSPoint, in f: NSRect) -> Action? {
        let edge: CGFloat = 6, corner: CGFloat = 60
        let left = p.x <= f.minX + edge, right = p.x >= f.maxX - edge
        let top = p.y >= f.maxY - edge, bottom = p.y <= f.minY + edge
        let nearTop = p.y >= f.maxY - corner, nearBottom = p.y <= f.minY + corner
        let nearLeft = p.x <= f.minX + corner, nearRight = p.x >= f.maxX - corner
        if (left && nearTop) || (top && nearLeft) { return .topLeft }
        if (right && nearTop) || (top && nearRight) { return .topRight }
        if (left && nearBottom) || (bottom && nearLeft) { return .bottomLeft }
        if (right && nearBottom) || (bottom && nearRight) { return .bottomRight }
        if left { return .leftHalf }
        if right { return .rightHalf }
        if top { return .maximize }
        return nil
    }

    // MARK: - Accessibility helpers (AX dùng gốc toạ độ trên-trái của màn hình chính)

    private static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    private static func axPoint(_ p: NSPoint) -> CGPoint { CGPoint(x: p.x, y: primaryHeight - p.y) }

    static func focusedWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &v) == .success, let v else { return nil }
        return (v as! AXUIElement)
    }

    private static func role(of el: AXUIElement) -> String? {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &v)
        return v as? String
    }

    private static func position(of win: AXUIElement) -> CGPoint? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(win, kAXPositionAttribute as CFString, &v) == .success, let v else { return nil }
        var p = CGPoint.zero
        AXValueGetValue(v as! AXValue, .cgPoint, &p)
        return p
    }

    /// Khung cửa sổ theo toạ độ Cocoa
    static func frame(of win: AXUIElement) -> NSRect? {
        var sv: CFTypeRef?
        guard let pos = position(of: win),
              AXUIElementCopyAttributeValue(win, kAXSizeAttribute as CFString, &sv) == .success, let sv else { return nil }
        var size = CGSize.zero
        AXValueGetValue(sv as! AXValue, .cgSize, &size)
        return NSRect(x: pos.x, y: primaryHeight - pos.y - size.height, width: size.width, height: size.height)
    }

    static func setFrame(_ f: NSRect, of win: AXUIElement) {
        var pos = CGPoint(x: f.minX, y: primaryHeight - f.maxY)
        var size = f.size
        guard let posV = AXValueCreate(.cgPoint, &pos), let sizeV = AXValueCreate(.cgSize, &size) else { return }
        // Đặt kích thước → vị trí → kích thước lần nữa: tránh bị giới hạn khi chuyển giữa các màn hình
        AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, sizeV)
        AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, posV)
        AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, sizeV)
    }

    private static func screen(for frame: NSRect) -> NSScreen? {
        let c = NSPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { NSMouseInRect(c, $0.frame, false) } ?? NSScreen.main
    }

    private static func windowKey(_ win: AXUIElement) -> String {
        var pid: pid_t = 0
        AXUIElementGetPid(win, &pid)
        return "\(pid)-\(CFHash(win))"
    }
}

/// Khung xem trước bo góc, mờ, hiện khi kéo cửa sổ ra mép.
private final class SnapPreview {
    private var panel: NSPanel?

    func show(_ frame: NSRect) {
        let panel = self.panel ?? make()
        self.panel = panel
        if !panel.isVisible {
            panel.setFrame(frame.insetBy(dx: 40, dy: 40), display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.allowsImplicitAnimation = true
            panel.animator().setFrame(frame.insetBy(dx: 6, dy: 6), display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: { panel.orderOut(nil) })
    }

    private func make() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.ignoresMouseEvents = true
        p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .transient]
        let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 14
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 2
        effect.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.8).cgColor
        let tint = NSView(frame: effect.bounds)
        tint.wantsLayer = true
        tint.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor
        tint.autoresizingMask = [.width, .height]
        effect.addSubview(tint)
        p.contentView = effect
        return p
    }
}

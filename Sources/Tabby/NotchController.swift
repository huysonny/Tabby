import AppKit
import SwiftUI
import Combine

final class NotchModel: ObservableObject {
    enum Page: String, CaseIterable { case home, media, devices, system, weather, claude }
    @Published var expanded = false
    @Published var page: Page = .home
    @Published var notchSize = CGSize(width: 200, height: 32)
    @Published var hasNotch = false
    @Published var flashDone = false

    static let expandedSize = CGSize(width: 620, height: 250)
    static let sideWidth: CGFloat = 92

    /// Có notch thật: hai bên notch. Không có notch: khối đen ôm vừa dòng ngày giờ, có hoạt động thì giãn thêm hai bên.
    func collapsedSize(activity: Bool) -> CGSize {
        if !hasNotch && Settings.shared.notchShowClock {
            let w = Self.clockWidth() + Self.clockPadding * 2 + (activity ? Self.sideWidth * 2 : 0)
            return CGSize(width: w, height: notchSize.height)
        }
        return CGSize(width: notchSize.width + (activity ? Self.sideWidth * 2 : 0), height: notchSize.height)
    }

    static let clockPadding: CGFloat = 18
    static let clockFont: NSFont = {
        let base = NSFont.systemFont(ofSize: 12, weight: .semibold)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 12) } ?? base
    }()

    /// Bề rộng dòng "Thứ Tư 09/12/2026 16:48" hiện tại
    static func clockWidth() -> CGFloat {
        let text = ClockText.full(Date())
        if let c = cachedClock, c.text == text { return c.width } // chỉ đo lại khi đổi phút
        let w = ceil((text as NSString).size(withAttributes: [.font: clockFont]).width) + 2
        cachedClock = (text, w)
        return w
    }
    private static var cachedClock: (text: String, width: CGFloat)?
}

private final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// "Tai thỏ" kiểu Dynamic Island: một panel trong suốt đặt ngay trên notch,
/// rê chuột vào thì mở rộng; tự mở khi Claude cần bạn xác nhận.
final class NotchController {
    private let model = NotchModel()
    private let hub = ClaudeHub.shared
    private var panel: NSPanel?
    private var timer: Timer?
    private var hoverStart: Date?
    private var leaveStart: Date?
    private var bag = Set<AnyCancellable>()
    private var screenObserver: Any?
    private var openedByAsk = false

    func start() {
        guard panel == nil else { return }
        let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: NotchView(model: model, hub: hub, nowPlaying: .shared)
            .environment(\.notchActions, NotchActions(collapse: { [weak self] in self?.setExpanded(false) })))
        self.panel = panel
        layout()
        panel.orderFrontRegardless()

        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                                object: nil, queue: .main) { [weak self] _ in self?.layout() }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in self?.trackMouse() }

        hub.$pending.receive(on: RunLoop.main).sink { [weak self] list in
            guard let self else { return }
            if !list.isEmpty && Settings.shared.notchOpenOnAsk && !self.model.expanded {
                self.openedByAsk = true
                self.setExpanded(true)
            } else if list.isEmpty && self.openedByAsk {
                self.openedByAsk = false
                self.setExpanded(false)
            }
        }.store(in: &bag)

        hub.$finishedPulse.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in
            guard let self else { return }
            withAnimation { self.model.flashDone = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { withAnimation { self.model.flashDone = false } }
        }.store(in: &bag)
    }

    func stop() {
        timer?.invalidate(); timer = nil
        panel?.orderOut(nil); panel = nil
        if let o = screenObserver { NotificationCenter.default.removeObserver(o) }
        bag.removeAll()
    }

    private var screen: NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    private func layout() {
        guard let panel else { return }
        panel.sharingType = Settings.shared.notchHideInCapture ? .none : .readOnly // ẩn khi chụp / quay màn hình
        let s = screen
        if s.safeAreaInsets.top > 0, let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea {
            model.hasNotch = true
            model.notchSize = CGSize(width: s.frame.width - left.width - right.width, height: s.safeAreaInsets.top)
        } else {
            model.hasNotch = false
            model.notchSize = CGSize(width: 190, height: max(24, s.frame.maxY - s.visibleFrame.maxY))
        }
        let size = NotchModel.expandedSize
        panel.setFrame(NSRect(x: s.frame.midX - size.width / 2, y: s.frame.maxY - size.height, width: size.width, height: size.height),
                       display: true)
    }

    private var hasActivity: Bool {
        !hub.pending.isEmpty || hub.isWorking || model.flashDone || NowPlaying.shared.track?.isPlaying == true
            || (Settings.shared.notchShowClock && model.hasNotch) || DeviceMonitor.shared.hasIndicators
    }

    /// Vùng (toạ độ màn hình) đang được vẽ, để quyết định hover / click xuyên qua.
    private func activeRect() -> NSRect {
        let s = screen
        let size = model.expanded ? NotchModel.expandedSize : model.collapsedSize(activity: hasActivity)
        return NSRect(x: s.frame.midX - size.width / 2, y: s.frame.maxY - size.height, width: size.width, height: size.height)
    }

    private var lastMinute = -1

    private func trackMouse() {
        // Mỗi phút vẽ lại để khối đen khớp bề rộng dòng ngày giờ mới
        let minute = Calendar.current.component(.minute, from: Date())
        if minute != lastMinute { lastMinute = minute; model.objectWillChange.send() }
        let mouse = NSEvent.mouseLocation
        let rect = activeRect()
        if model.expanded {
            let inside = rect.insetBy(dx: -12, dy: -12).contains(mouse)
            if inside { leaveStart = nil; return }
            if !hub.pending.isEmpty { return } // đang chờ bạn trả lời thì giữ mở
            if leaveStart == nil { leaveStart = Date() }
            if Date().timeIntervalSince(leaveStart!) > 0.35 { setExpanded(false) }
        } else {
            guard Settings.shared.notchOpenOnHover else { return }
            let inside = rect.insetBy(dx: -4, dy: -2).contains(mouse)
            if !inside { hoverStart = nil; return }
            if hoverStart == nil { hoverStart = Date() }
            if Date().timeIntervalSince(hoverStart!) > 0.12 { setExpanded(true) }
        }
    }

    func setExpanded(_ value: Bool) {
        guard model.expanded != value else { return }
        hoverStart = nil; leaveStart = nil
        if !value { openedByAsk = false }
        NowPlaying.shared.wantsProgress = value
        withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { model.expanded = value }
        panel?.ignoresMouseEvents = !value
    }

    func toggle() { setExpanded(!model.expanded) }

    func refresh() { layout() }
}

struct NotchActions {
    var collapse: () -> Void = {}
}

private struct NotchActionsKey: EnvironmentKey { static let defaultValue = NotchActions() }
extension EnvironmentValues {
    var notchActions: NotchActions {
        get { self[NotchActionsKey.self] }
        set { self[NotchActionsKey.self] = newValue }
    }
}

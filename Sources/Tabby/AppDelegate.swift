import AppKit
import SwiftUI
import Carbon
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let switcher = WindowSwitcher()
    private let clipboardPanel = ClipboardPanel()
    private let smoothScroll = SmoothScroll()
    private let notch = NotchController()
    private let snapper = WindowSnapper()
    private var snapConfig: (Bool, Bool)?
    private var clipboardHotKey: HotKey?
    private var notchHotKey: HotKey?
    private var clipboardMenuItem: NSMenuItem?
    private var notchMenuItem: NSMenuItem?
    private var settingsWindow: NSWindow?
    private var bag = Set<AnyCancellable>()
    private var axPoll: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.write("khởi động: accessibility=\(Permissions.accessibility) screenRecording=\(Permissions.screenRecording)")
        // Mọi lệnh Accessibility chờ app khác tối đa 0,5 giây (mặc định 6 giây) để app treo không làm Tabby khựng
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
        setupStatusItem()
        // Xin quyền Ghi màn hình để ⌥Tab / ⌘Tab hiện ảnh từng cửa sổ (macOS thêm Tabby vào danh sách và hỏi bạn)
        if Settings.shared.switcherThumbnails && !Permissions.screenRecording {
            Permissions.requestScreenRecording()
        }
        ClaudeHub.shared.start()
        // Hooks Claude còn trỏ tới đường dẫn cũ (đổi tên app / di chuyển app) → tự cập nhật
        if HookInstaller.isInstalled && HookInstaller.needsPathUpdate {
            do {
                try HookInstaller.install(replaceFigghost: false)
                Log.write("đã cập nhật đường dẫn hooks Claude")
            } catch {
                Log.write("cập nhật hooks lỗi: \(error.localizedDescription)")
            }
        }

        if !Permissions.accessibility {
            Permissions.requestAccessibility()
            // Chờ người dùng cấp quyền rồi tự bật các tính năng cần event tap
            axPoll = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
                guard Permissions.accessibility else { return }
                t.invalidate()
                self?.applySettings()
            }
        }

        Settings.shared.objectWillChange
            .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
            .sink { [weak self] in self?.applySettings() }
            .store(in: &bag)
        applySettings()
        Updater.shared.start()

        if !UserDefaults.standard.bool(forKey: "didShowWelcome") {
            UserDefaults.standard.set(true, forKey: "didShowWelcome")
            openSettings()
        }
    }

    /// App không có icon ở Dock, nên mở lại app (Spotlight, Launchpad, bấm đúp) sẽ hiện cửa sổ Cài đặt.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        ClaudeHub.shared.stop()
    }

    private var registeredShortcuts: [Shortcut] = []

    /// Đăng ký lại phím tắt toàn cục khi người dùng đổi trong Cài đặt.
    private func registerHotKeys() {
        let s = Settings.shared
        let wanted = s.recordingShortcut ? [] : [s.clipboardShortcut, s.notchShortcut]
        guard wanted != registeredShortcuts else { return }
        registeredShortcuts = wanted
        clipboardHotKey = nil
        notchHotKey = nil
        guard !wanted.isEmpty else { return }
        clipboardHotKey = HotKey(keyCode: s.clipboardShortcut.keyCode, modifiers: s.clipboardShortcut.modifiers) { [weak self] in
            guard Settings.shared.clipboardEnabled else { return }
            self?.clipboardPanel.toggle()
        }
        notchHotKey = HotKey(keyCode: s.notchShortcut.keyCode, modifiers: s.notchShortcut.modifiers) { [weak self] in
            self?.notch.toggle()
        }
        clipboardMenuItem?.title = "Lịch sử clipboard   \(s.clipboardShortcut.label)"
        notchMenuItem?.title = "Mở / đóng tai thỏ   \(s.notchShortcut.label)"
    }

    private func applySettings() {
        let s = Settings.shared
        registerHotKeys()
        if s.switcherEnabled { switcher.start() } else { switcher.stop() }
        if s.smoothScrollEnabled { smoothScroll.start() } else { smoothScroll.stop() }
        if s.clipboardEnabled { ClipboardStore.shared.start() } else { ClipboardStore.shared.stop() }
        if s.notchEnabled { notch.start(); notch.refresh(); NowPlaying.shared.start(); DeviceMonitor.shared.start() }
        else { notch.stop(); NowPlaying.shared.stop(); DeviceMonitor.shared.stop() }
        if s.notchEnabled && (s.showCPU || s.showRAM) { SystemStats.shared.start() } else { SystemStats.shared.stop() }
        if s.notchEnabled && s.showWeather { Weather.shared.start() } else { Weather.shared.stop() }

        // Chia cửa sổ: chỉ đăng ký lại khi cấu hình đổi
        let snap = (s.snapHotkeys && !s.recordingShortcut, s.snapDrag && Permissions.accessibility)
        if snapConfig == nil || snapConfig! != snap {
            snapConfig = snap
            snapper.apply(hotkeys: snap.0, drag: snap.1)
        }
    }

    // MARK: - Menu bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // Icon riêng (tạo từ Resources/custom-icon.*) nếu có, không thì dùng biểu tượng hệ thống
        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"), let img = NSImage(contentsOf: url) {
            let h: CGFloat = 20
            img.size = NSSize(width: img.size.width / img.size.height * h, height: h)
            statusItem.button?.image = img
        } else {
            statusItem.button?.image = NSImage(systemSymbolName: "rectangle.stack.fill", accessibilityDescription: "Tabby")
        }
        let menu = NSMenu()
        clipboardMenuItem = menu.addItem(withTitle: "Lịch sử clipboard", action: #selector(openClipboard), keyEquivalent: "")
        clipboardMenuItem?.target = self
        notchMenuItem = menu.addItem(withTitle: "Mở / đóng tai thỏ", action: #selector(toggleNotch), keyEquivalent: "")
        notchMenuItem?.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Cài đặt…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Kiểm tra cập nhật…", action: #selector(checkUpdates), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Thoát Tabby", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func openClipboard() { clipboardPanel.show() }
    @objc private func toggleNotch() { notch.toggle() }
    @objc private func checkUpdates() { Updater.shared.check(manual: true) }

    @objc func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "Tabby"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView(settings: .shared))
            w.center()
            w.delegate = self
            settingsWindow = w
        }
        // App nền (accessory) không được macOS cho đưa cửa sổ lên trước app khác,
        // nên tạm chuyển sang app thường (có icon Dock) trong lúc mở Cài đặt.
        NSApp.setActivationPolicy(.regular)
        NSApp.unhide(nil)
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        // Lần đầu đổi activation policy, macOS cần một nhịp runloop mới thật sự đưa app lên trước
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            NSApp.activate(ignoringOtherApps: true)
            self?.settingsWindow?.makeKeyAndOrderFront(nil)
        }
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === settingsWindow else { return }
        // Đóng Cài đặt thì quay lại chạy nền, ẩn icon Dock
        NSApp.setActivationPolicy(.accessory)
    }
}

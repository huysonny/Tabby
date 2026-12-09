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
    private var clipboardHotKey: HotKey?
    private var notchHotKey: HotKey?
    private var settingsWindow: NSWindow?
    private var bag = Set<AnyCancellable>()
    private var axPoll: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.write("khởi động: accessibility=\(Permissions.accessibility) screenRecording=\(Permissions.screenRecording)")
        setupStatusItem()
        // Xin quyền Ghi màn hình để ⌥Tab / ⌘Tab hiện ảnh từng cửa sổ (macOS thêm GhostTab vào danh sách và hỏi bạn)
        if Settings.shared.switcherThumbnails && !Permissions.screenRecording {
            Permissions.requestScreenRecording()
        }
        ClaudeHub.shared.start()

        if !Permissions.accessibility {
            Permissions.requestAccessibility()
            // Chờ người dùng cấp quyền rồi tự bật các tính năng cần event tap
            axPoll = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
                guard Permissions.accessibility else { return }
                t.invalidate()
                self?.applySettings()
            }
        }

        // ⌘⇧V: lịch sử clipboard, ⌃⌥N: mở/đóng notch
        clipboardHotKey = HotKey(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(cmdKey | shiftKey)) { [weak self] in
            guard Settings.shared.clipboardEnabled else { return }
            self?.clipboardPanel.toggle()
        }
        notchHotKey = HotKey(keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(controlKey | optionKey)) { [weak self] in
            self?.notch.toggle()
        }

        Settings.shared.objectWillChange
            .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
            .sink { [weak self] in self?.applySettings() }
            .store(in: &bag)
        applySettings()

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

    private func applySettings() {
        let s = Settings.shared
        if s.switcherEnabled { switcher.start() } else { switcher.stop() }
        if s.smoothScrollEnabled { smoothScroll.start() } else { smoothScroll.stop() }
        if s.clipboardEnabled { ClipboardStore.shared.start() } else { ClipboardStore.shared.stop() }
        if s.notchEnabled { notch.start(); notch.refresh(); NowPlaying.shared.start() } else { notch.stop(); NowPlaying.shared.stop() }
    }

    // MARK: - Menu bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.stack.fill", accessibilityDescription: "GhostTab")
        let menu = NSMenu()
        menu.addItem(withTitle: "Lịch sử clipboard   ⌘⇧V", action: #selector(openClipboard), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Mở / đóng tai thỏ   ⌃⌥N", action: #selector(toggleNotch), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Cài đặt…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Thoát GhostTab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    @objc private func openClipboard() { clipboardPanel.show() }
    @objc private func toggleNotch() { notch.toggle() }

    @objc func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "GhostTab"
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

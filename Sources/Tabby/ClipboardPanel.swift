import AppKit
import SwiftUI
import Carbon

final class ClipboardPanelModel: ObservableObject {
    @Published var query = ""
    @Published var selected = 0
}

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Bảng lịch sử clipboard, mở bằng ⌘⇧V. ↑↓ chọn, Enter dán, ⌘P ghim, ⌘⌫ xoá, Esc đóng.
final class ClipboardPanel {
    private let store = ClipboardStore.shared
    private let model = ClipboardPanelModel()
    private var panel: NSPanel?
    private var keyMonitor: Any?
    private var clickMonitor: Any?
    private var previousApp: NSRunningApplication?

    var filtered: [ClipItem] {
        let q = model.query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = store.items.filter { $0.pinned } + store.items.filter { !$0.pinned }
        guard !q.isEmpty else { return all }
        return all.filter { $0.preview.lowercased().contains(q) || ($0.appName?.lowercased().contains(q) ?? false) }
    }

    func toggle() { panel?.isVisible == true ? close() : show() }

    func show() {
        previousApp = NSWorkspace.shared.frontmostApplication
        model.query = ""
        model.selected = 0
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main!
        let size = NSSize(width: 620, height: 460)
        panel.setFrame(NSRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.midY - size.height / 2 + 60,
                              width: size.width, height: size.height), display: true)
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.handleKey(e) ?? e }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.close() }
    }

    func close() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        if let m = clickMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = nil; clickMonitor = nil
        panel?.orderOut(nil)
    }

    private func handleKey(_ e: NSEvent) -> NSEvent? {
        let list = filtered
        let cmd = e.modifierFlags.contains(.command)
        switch Int(e.keyCode) {
        case kVK_Escape: close(); return nil
        case kVK_DownArrow: model.selected = min(model.selected + 1, max(list.count - 1, 0)); return nil
        case kVK_UpArrow: model.selected = max(model.selected - 1, 0); return nil
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if list.indices.contains(model.selected) { paste(list[model.selected]) }
            return nil
        case kVK_Delete where cmd:
            if list.indices.contains(model.selected) { store.delete(list[model.selected]) }
            return nil
        case kVK_ANSI_P where cmd:
            if list.indices.contains(model.selected) { store.togglePin(list[model.selected]) }
            return nil
        default:
            // ⌘1..⌘9: dán nhanh item thứ n
            if cmd, let n = Int(e.charactersIgnoringModifiers ?? ""), (1...9).contains(n), list.indices.contains(n - 1) {
                paste(list[n - 1]); return nil
            }
            return e
        }
    }

    func paste(_ item: ClipItem) {
        store.copyToPasteboard(item)
        close()
        let target = previousApp
        target?.activate()
        guard Settings.shared.clipboardAutoPaste, Permissions.accessibility else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            let src = CGEventSource(stateID: .combinedSessionState)
            let down = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true)
            let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
            down?.flags = .maskCommand; up?.flags = .maskCommand
            down?.post(tap: .cghidEventTap); up?.post(tap: .cghidEventTap)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = NSHostingView(rootView: ClipboardListView(owner: self, store: store, model: model))
        return panel
    }
}

struct ClipboardListView: View {
    let owner: ClipboardPanel
    @ObservedObject var store: ClipboardStore
    @ObservedObject var model: ClipboardPanelModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        let list = owner.filtered
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Tìm trong lịch sử clipboard…", text: $model.query)
                    .textFieldStyle(.plain).font(.system(size: 15))
                    .focused($searchFocused)
                    .onChange(of: model.query) { _, _ in model.selected = 0 }
                Text("\(store.items.count) mục").font(.caption).foregroundStyle(.secondary)
            }
            .padding(14)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, item in
                            row(item, index: i, selected: i == model.selected)
                                .id(item.id)
                                .onTapGesture { owner.paste(item) }
                                .contextMenu {
                                    Button(item.pinned ? "Bỏ ghim" : "Ghim") { store.togglePin(item) }
                                    Button("Xoá") { store.delete(item) }
                                    if item.appBundle != nil, let app = item.appName {
                                        Divider()
                                        Button("Không lưu từ \(app) nữa") { store.ignoreApp(of: item) }
                                    }
                                }
                        }
                    }
                    .padding(6)
                }
                .onChange(of: model.selected) { _, s in
                    if list.indices.contains(s) { proxy.scrollTo(list[s].id) }
                }
            }
            Divider()
            HStack {
                Text("↵ dán   ⌘P ghim   ⌘⌫ xoá   ⌘1–9 dán nhanh   esc đóng")
                Spacer()
                Button("Xoá tất cả (trừ mục ghim)") { store.clearUnpinned() }.buttonStyle(.link)
            }
            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 14).padding(.vertical, 8)
        }
        .background(VisualEffect(material: .popover).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)))
        .onAppear { searchFocused = true }
    }

    @ViewBuilder
    private func row(_ item: ClipItem, index: Int, selected: Bool) -> some View {
        HStack(spacing: 10) {
            Group {
                switch item.kind {
                case .image:
                    if let img = store.image(for: item) {
                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                            .frame(width: 64, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                case .file:
                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.text ?? "")).resizable().frame(width: 28, height: 28)
                case .text:
                    Image(systemName: "doc.plaintext").foregroundStyle(.secondary).frame(width: 28)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.preview).lineLimit(2).font(.system(size: 13))
                HStack(spacing: 6) {
                    if let app = item.appName { Text(app) }
                    Text(item.date, style: .relative)
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if item.pinned { Image(systemName: "pin.fill").foregroundStyle(.orange).font(.caption) }
            if index < 9 { Text("⌘\(index + 1)").font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color.accentColor.opacity(0.3) : .clear))
        .contentShape(Rectangle())
    }
}

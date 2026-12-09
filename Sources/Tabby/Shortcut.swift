import AppKit
import Carbon
import SwiftUI

/// Phím tắt toàn cục do người dùng đặt (keyCode + modifier kiểu Carbon).
struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var key: String

    static let clipboardDefault = Shortcut(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(cmdKey | shiftKey), key: "V")
    static let notchDefault = Shortcut(keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(controlKey | optionKey), key: "N")

    var label: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + key
    }

    init(keyCode: UInt32, modifiers: UInt32, key: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.key = key
    }

    /// Tạo từ sự kiện bàn phím; cần ít nhất một phím ⌘ / ⌃ / ⌥.
    init?(event: NSEvent) {
        let f = event.modifierFlags
        var m: UInt32 = 0
        if f.contains(.command) { m |= UInt32(cmdKey) }
        if f.contains(.control) { m |= UInt32(controlKey) }
        if f.contains(.option) { m |= UInt32(optionKey) }
        guard m != 0 else { return nil }
        if f.contains(.shift) { m |= UInt32(shiftKey) }
        keyCode = UInt32(event.keyCode)
        modifiers = m
        key = Self.name(for: Int(event.keyCode), fallback: event.charactersIgnoringModifiers)
    }

    private static func name(for code: Int, fallback: String?) -> String {
        let special: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let s = special[code] { return s }
        return (fallback ?? "?").uppercased()
    }
}

/// Ô ghi phím tắt: bấm vào rồi nhấn tổ hợp phím mới. Esc để huỷ.
struct ShortcutRecorder: View {
    @Binding var shortcut: Shortcut
    let defaultValue: Shortcut
    @State private var recording = false
    @State private var monitor: Any?
    @State private var warning = false

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? (warning ? "Cần có ⌘, ⌃ hoặc ⌥" : "Nhấn tổ hợp phím…") : shortcut.label)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .frame(minWidth: 120)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.bordered)
            .tint(recording ? .accentColor : nil)
            if shortcut != defaultValue && !recording {
                Button { shortcut = defaultValue } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.borderless).help("Về mặc định (\(defaultValue.label))")
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        warning = false
        Settings.shared.recordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == UInt16(kVK_Escape) { stop(); return nil }
            if let s = Shortcut(event: e) {
                shortcut = s
                stop()
            } else {
                warning = true
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        Settings.shared.recordingShortcut = false
    }
}

import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @State private var axGranted = Permissions.accessibility
    @State private var screenGranted = Permissions.screenRecording
    @State private var hooksInstalled = HookInstaller.isInstalled
    @State private var message: String?
    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("Quyền hệ thống") {
                permissionRow("Accessibility", detail: "Cần cho ⌥Tab, cuộn mượt, tự dán", granted: axGranted) {
                    Permissions.requestAccessibility()
                    Permissions.openPrivacyPane("Privacy_Accessibility")
                }
                permissionRow("Ghi màn hình", detail: "Cần cho ảnh thu nhỏ cửa sổ trong ⌥Tab", granted: screenGranted) {
                    Permissions.requestScreenRecording()
                    Permissions.openPrivacyPane("Privacy_ScreenCapture")
                }
            }

            Section("Chung") {
                Toggle("Mở Tabby cùng máy", isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
            }

            Section("Chia cửa sổ") {
                Toggle("Phím tắt ⌃⌥ + phím", isOn: $settings.snapHotkeys)
                if settings.snapHotkeys {
                    Text(WindowSnapper.Action.allCases.map { "⌃⌥\($0.key.1) \($0.title)" }.joined(separator: "  ·  "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Kéo cửa sổ ra mép màn hình để chia", isOn: $settings.snapDrag)
                Text("Mép trái / phải: nửa màn hình · mép trên: toàn màn hình · góc: ¼ màn hình").font(.caption).foregroundStyle(.secondary)
            }

            Section("Tiện ích trên tai thỏ") {
                Toggle("CPU", isOn: $settings.showCPU)
                Toggle("RAM", isOn: $settings.showRAM)
                Toggle("Thời tiết", isOn: $settings.showWeather)
                if settings.showWeather {
                    HStack {
                        Text("Thành phố")
                        TextField("Để trống = tự đoán theo mạng", text: $settings.weatherCity)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { Weather.shared.refresh() }
                        Button("Cập nhật") { Weather.shared.refresh() }
                    }
                    Text("Dữ liệu từ Open-Meteo. Nếu để trống, vị trí được đoán theo địa chỉ IP (mức thành phố) qua ipwho.is.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("Chuyển cửa sổ") {
                Toggle("Bật", isOn: $settings.switcherEnabled)
                Picker("Phím giữ", selection: $settings.switcherModifier) {
                    Text("⌥ Option + Tab").tag("option")
                    Text("⌘ Command + Tab (thay của macOS)").tag("command")
                }
                Toggle("Hiện ảnh thu nhỏ cửa sổ", isOn: $settings.switcherThumbnails)
                Text("Giữ \(settings.switcherModifier == "command" ? "⌘" : "⌥") rồi nhấn Tab / ⇧Tab, ← →. Thả phím giữ để chuyển, Esc để huỷ.").font(.caption).foregroundStyle(.secondary)
            }

            Section("Lịch sử clipboard") {
                Toggle("Bật", isOn: $settings.clipboardEnabled)
                LabeledContent("Phím tắt mở") {
                    ShortcutRecorder(shortcut: $settings.clipboardShortcut, defaultValue: .clipboardDefault)
                }
                Toggle("Chỉ lưu khi bấm ⌘C / ⌘X", isOn: $settings.clipboardOnlyCopyKeys)
                if settings.clipboardOnlyCopyKeys {
                    Text("Bỏ qua bôi đen tự copy và app tự ghi clipboard. Copy bằng chuột phải / menu Edit sẽ không được lưu. Chụp màn hình vào clipboard (⌃⇧⌘3/4) vẫn được lưu.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Tự dán sau khi chọn", isOn: $settings.clipboardAutoPaste)
                Stepper("Giữ tối đa \(settings.clipboardLimit) mục", value: $settings.clipboardLimit, in: 50...2000, step: 50)
                if !settings.clipboardIgnoredApps.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Không lưu từ các app:").font(.caption).foregroundStyle(.secondary)
                        ForEach(settings.clipboardIgnoredApps, id: \.self) { b in
                            HStack {
                                Image(nsImage: DeviceMonitor.icon(for: b)).resizable().frame(width: 16, height: 16)
                                Text(NSWorkspace.shared.urlForApplication(withBundleIdentifier: b)?.deletingPathExtension().lastPathComponent ?? b)
                                Spacer()
                                Button("Bỏ chặn") { settings.clipboardIgnoredApps.removeAll { $0 == b } }.buttonStyle(.link)
                            }
                        }
                    }
                }
                Text("Chuột phải vào một mục trong lịch sử → \"Không lưu từ app này nữa\" để chặn app tự ghi clipboard.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Cuộn mượt cho chuột") {
                Toggle("Bật", isOn: $settings.smoothScrollEnabled)
                Toggle("Đảo chiều cuộn", isOn: $settings.scrollReverse)
                HStack { Text("Bước cuộn"); Slider(value: $settings.scrollStep, in: 30...240); Text("\(Int(settings.scrollStep)) px").monospacedDigit() }
                HStack { Text("Độ mượt"); Slider(value: $settings.scrollDurationMs, in: 80...600); Text("\(Int(settings.scrollDurationMs)) ms").monospacedDigit() }
            }

            Section("Tai thỏ") {
                Toggle("Bật", isOn: $settings.notchEnabled)
                LabeledContent("Phím tắt mở / đóng") {
                    ShortcutRecorder(shortcut: $settings.notchShortcut, defaultValue: .notchDefault)
                }
                Toggle("Rê chuột vào để mở", isOn: $settings.notchOpenOnHover)
                Toggle("Hiện giờ khi thu gọn", isOn: $settings.notchShowClock)
                Toggle("Tự mở khi Claude cần xác nhận / hỏi", isOn: $settings.notchOpenOnAsk)
                Toggle("Ẩn khi chụp / quay màn hình", isOn: $settings.notchHideInCapture)
                Toggle("Hiện tin chưa đọc (badge trên Dock)", isOn: $settings.unreadEnabled)
                if settings.unreadEnabled {
                    Picker("Khi tai thỏ thu gọn", selection: $settings.unreadCollapsed) {
                        Text("Không hiện").tag("never")
                        Text("Chỉ khi có tin mới").tag("new")
                        Text("Luôn hiện số tin").tag("always")
                    }
                    .padding(.leading, 16)
                    Toggle("Chỉ app chat (Zalo, Messenger, Slack, Teams, Telegram, Discord, Mail…)", isOn: $settings.unreadChatOnly)
                        .padding(.leading, 16)
                }
                Toggle("Báo app đang dùng micro", isOn: $settings.micIndicatorEnabled)
                Toggle("Pin thiết bị Bluetooth (AirPods, chuột, bàn phím…)", isOn: $settings.bluetoothEnabled)
                Stepper("Chờ trả lời trên tai thỏ: \(settings.approvalWaitSeconds)s", value: $settings.approvalWaitSeconds, in: 10...110, step: 10)
                Text("Hết thời gian chờ, Claude Code sẽ hỏi lại trong terminal như bình thường.").font(.caption).foregroundStyle(.secondary)
            }

            Section("Cập nhật") {
                Toggle("Tự kiểm tra bản mới", isOn: $settings.autoCheckUpdates)
                HStack {
                    Text("Đang dùng Tabby \(Updater.shared.currentVersion)").foregroundStyle(.secondary)
                    Spacer()
                    Button("Kiểm tra ngay") { Updater.shared.check(manual: true) }
                }
            }

            Section("Claude Code") {
                HStack {
                    Label(hooksInstalled ? "Đã cài hooks + statusLine" : "Chưa cài hooks",
                          systemImage: hooksInstalled ? "checkmark.seal.fill" : "exclamationmark.triangle")
                        .foregroundStyle(hooksInstalled ? .green : .orange)
                    Spacer()
                    if hooksInstalled {
                        Button("Gỡ") { run { try HookInstaller.uninstall() } }
                    }
                    Button(hooksInstalled ? "Cài lại" : "Cài vào ~/.claude") { installHooks() }
                }
                Text("Hiển thị token (5h / 7 ngày), yêu cầu cấp quyền và câu hỏi của Claude trên tai thỏ. Có sao lưu settings.json.tabby-backup.")
                    .font(.caption).foregroundStyle(.secondary)
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 640)
        .onReceive(refresh) { _ in
            axGranted = Permissions.accessibility
            screenGranted = Permissions.screenRecording
            hooksInstalled = HookInstaller.isInstalled
        }
    }

    private func permissionRow(_ title: String, detail: String, granted: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "xmark.circle").foregroundStyle(granted ? .green : .red)
            VStack(alignment: .leading) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !granted { Button("Cấp quyền", action: action) }
        }
    }

    private func installHooks() {
        var replace = false
        if HookInstaller.hasFigghostHooks {
            let alert = NSAlert()
            alert.messageText = "Phát hiện hooks của Figghost"
            alert.informativeText = "Nếu giữ cả hai, mỗi yêu cầu cấp quyền sẽ hiện ở cả Figghost và Tabby. Thay hooks của Figghost bằng Tabby?"
            alert.addButton(withTitle: "Thay thế Figghost")
            alert.addButton(withTitle: "Giữ cả hai")
            alert.addButton(withTitle: "Huỷ")
            switch alert.runModal() {
            case .alertFirstButtonReturn: replace = true
            case .alertSecondButtonReturn: replace = false
            default: return
            }
        }
        run { try HookInstaller.install(replaceFigghost: replace) }
    }

    private func run(_ body: () throws -> Void) {
        do {
            try body()
            message = "Đã cập nhật ~/.claude/settings.json. Các phiên Claude Code đang mở sẽ nhận hooks mới ở lần chạy tiếp theo."
        } catch {
            message = "Lỗi: \(error.localizedDescription)"
        }
        hooksInstalled = HookInstaller.isInstalled
    }
}

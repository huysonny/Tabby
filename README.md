# GhostTab

App macOS chạy nền (menu bar) gộp các tính năng kiểu **AltTab** + **Figghost**:

| Tính năng | Phím tắt | Ghi chú |
|---|---|---|
| Chuyển cửa sổ kèm ảnh thu nhỏ | giữ `⌥` (hoặc `⌘`, chọn trong Cài đặt) + `Tab` / `⇧Tab`, `←` `→`, thả phím giữ để chuyển, `Esc` huỷ | Có cả cửa sổ bị thu nhỏ (minimize) |
| Thao tác trong switcher | `W` đóng cửa sổ · `M` thu nhỏ · `Q` thoát app · `F` buộc thoát (Force Quit) | Hoặc bấm các nút tròn trên ô đang chọn |
| Lịch sử clipboard (text, ảnh, file) | `⌘⇧V` (đổi được trong Cài đặt) | Tìm kiếm, `↵` dán, `⌘1–9` dán nhanh, `⌘P` ghim, `⌘⌫` xoá |
| Cuộn mượt cho chuột thường | — | Trackpad / Magic Mouse giữ nguyên |
| Tai thỏ (Dynamic Island) | rê chuột lên notch, hoặc `⌃⌥N` (đổi được trong Cài đặt) | Nhạc Spotify/Music, đồng hồ, Claude Code |

### Claude Code trên tai thỏ
- **Token / usage**: % đã dùng của phiên 5 giờ và tuần (7 ngày), context %, chi phí. Dữ liệu lấy qua `statusLine`, cần gói claude.ai Pro/Max.
- **Yêu cầu cấp quyền**: tai thỏ tự mở, bấm **Cho phép / Luôn cho phép / Từ chối** (hook `PermissionRequest`).
- **Câu hỏi của Claude** (`AskUserQuestion`): bấm chọn đáp án ngay trên tai thỏ.
- Trạng thái từng phiên: đang làm, chờ bạn, xong, lỗi.
- Nếu bạn không trả lời trong thời gian chờ (mặc định 90s), hoặc bấm "Trả lời trong terminal", Claude Code sẽ hỏi trong terminal như bình thường. Nếu GhostTab không chạy thì hook thoát êm và Claude Code không bị ảnh hưởng.

Cài hooks: **Cài đặt → Claude Code → Cài vào ~/.claude**. Thao tác này sửa `~/.claude/settings.json` và lưu bản sao lưu ở `settings.json.ghosttab-backup`. statusLine cũ của bạn (nếu có) vẫn được chạy nối tiếp.

## Build

Chỉ cần Command Line Tools (không cần Xcode), macOS 14 trở lên.

```bash
./build.sh            # tạo build/GhostTab.app
./build.sh --install  # và copy vào /Applications
```

**Icon riêng:** đặt ảnh vào `Resources/custom-icon.png` (hoặc `.jpg`) rồi build lại. Script sẽ tách nền đồng màu ở mép ảnh và đặt lên nền bo góc. File này nằm trong `.gitignore`, nên không bị đưa lên git.

Lần đầu chạy, cấp quyền **Accessibility** (cho ⌥Tab, cuộn mượt, tự dán) và **Ghi màn hình** (cho ảnh thu nhỏ). Nên chạy `./scripts/make_cert.sh` một lần trước khi build: script tạo chứng chỉ ký code tự ký "GhostTab Dev", nhờ đó macOS giữ quyền qua các lần build lại. Nếu không có chứng chỉ, app được ký ad-hoc và phải cấp lại quyền Accessibility sau mỗi lần build.

## Cấu trúc

```
Sources/GhostTab/
  main.swift              3 chế độ: app / --hook / --statusline
  WindowSwitcher.swift    event tap ⌥Tab, liệt kê cửa sổ (CGWindowList + AX), thumbnail (ScreenCaptureKit)
  ClipboardStore.swift    theo dõi NSPasteboard, lưu ~/Library/Application Support/GhostTab
  ClipboardPanel.swift    bảng ⌘⇧V
  SmoothScroll.swift      chặn cuộn theo nấc → phát lại cuộn pixel có easing
  NotchController/View    panel tai thỏ + giao diện SwiftUI
  NowPlaying.swift        Spotify / Music qua AppleScript
  ClaudeHub.swift         trạng thái phiên, yêu cầu chờ xác nhận, tạo JSON trả lời hook
  AgentSocketServer.swift unix socket nhận sự kiện từ hook
  HookClient.swift        `GhostTab --hook`
  StatusLineClient.swift  `GhostTab --statusline`
  HookInstaller.swift     cài / gỡ hooks trong ~/.claude/settings.json
```

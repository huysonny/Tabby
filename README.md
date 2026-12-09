<p align="center">
  <img src="Resources/custom-icon.jpg" width="160" alt="Tabby">
</p>

<h1 align="center">Tabby</h1>

<p align="center">
  App macOS chạy nền gộp <b>AltTab</b> (chuyển cửa sổ có ảnh xem trước như Windows), <b>lịch sử clipboard</b>,
  <b>cuộn chuột mượt</b> và <b>tai thỏ kiểu Dynamic Island</b> có nhạc, đồng hồ và Claude Code.
</p>

---

## Tính năng

### 🪟 Chuyển cửa sổ kiểu Windows (⌘Tab / ⌥Tab)
- Giữ **⌘** (hoặc **⌥**, chọn trong Cài đặt) rồi nhấn **Tab** để hiện lưới **ảnh xem trước của từng cửa sổ**, góc mỗi ô có icon app.
- `Tab` / `⇧Tab` / `←` `→` để chọn. Thả phím giữ thì chuyển sang cửa sổ đó, `Esc` để huỷ. Bấm chuột vào ô cũng chuyển được.
- Có cả **cửa sổ đang minimize**: dùng ảnh chụp gần nhất, hiện mờ hơn.
- Thao tác ngay trong switcher (vẫn giữ ⌘):

  | Phím | Tác dụng |
  |---|---|
  | `W` | Đóng cửa sổ |
  | `M` | Thu nhỏ (minimize) |
  | `Q` | Thoát app |
  | `F` | **Force Quit**: buộc thoát app bị treo |

  Các thao tác này cũng có nút tròn trên ô đang chọn.
- Hỗ trợ app Java như JetBrains Rider, DataGrip.

### 📋 Lịch sử clipboard (`⌘⇧V`)
- Lưu text, ảnh, file đã copy. Bỏ qua mật khẩu copy từ trình quản lý mật khẩu.
- Có ô tìm kiếm. `↵` để dán vào app đang dùng, `⌘1–9` để dán nhanh, `⌘P` để ghim, `⌘⌫` để xoá.
- Đổi được phím tắt trong Cài đặt.

### 🖱️ Cuộn mượt cho chuột thường
- Chuột có bánh xe cuộn sẽ cuộn mượt như trackpad. Chỉnh được bước cuộn, độ mượt và chiều cuộn.
- Trackpad và Magic Mouse giữ nguyên như cũ.

### 🏝️ Tai thỏ (Dynamic Island)
Khối đen ở giữa mép trên màn hình, trên MacBook có notch thì nằm ngay ở notch. **Rê chuột vào** hoặc nhấn `⌃⌥N` để mở rộng.

- **Khi thu gọn**: hiện `Thứ Tư 09/12/2026 15:33`, thumbnail bài nhạc hoặc video đang phát, và linh vật Claude khi Claude đang làm việc.
- **Tab 🏠 Trang chủ**: giờ, ngày và các nguồn nhạc đang phát.
- **Tab 🎵 Nhạc**: ảnh bìa hoặc thumbnail lớn, tiến độ, nút ⏮ ⏯ ⏭.
  - Hỗ trợ **Spotify**, **Apple Music** và **YouTube** trên Chrome, Safari, Edge, Brave, Arc.
  - **Nghe nhiều nguồn cùng lúc** (vd. Spotify + YouTube): mỗi nguồn có thẻ và nút điều khiển riêng.
- **Tab ✱ Claude**: % token đã dùng của **phiên 5 giờ** và **tuần**, context, chi phí, trạng thái từng phiên Claude Code.

### 🤖 Claude Code trên tai thỏ
- Khi Claude **xin quyền** (chạy lệnh, sửa file…), tai thỏ tự mở với nút **Cho phép / Luôn cho phép / Từ chối**.
- Khi Claude **hỏi bạn** (AskUserQuestion), bấm chọn đáp án ngay trên tai thỏ.
- Linh vật pixel của Claude nhún nhảy khi Claude đang làm việc.
- Tai thỏ không lưu và không hiện nội dung câu hỏi hay câu trả lời của Claude.
- Không trả lời trong thời gian chờ (mặc định 90 giây), hoặc Tabby không chạy, thì Claude Code hỏi trong terminal như bình thường.

---

## Cài đặt

Yêu cầu: **macOS 14 (Sonoma) trở lên** và **Command Line Tools** (không cần Xcode đầy đủ):

```bash
xcode-select --install
```

### 1. Tải code và build

```bash
git clone https://github.com/huysonny/Tabby.git
cd Tabby
./scripts/make_cert.sh      # chỉ chạy 1 lần: tạo chứng chỉ ký để macOS nhớ quyền qua các lần build
./build.sh --install        # build rồi cài vào /Applications/Tabby.app và mở app
```

Icon app và icon thanh menu được tạo tự động từ `Resources/custom-icon.jpg`. Muốn dùng ảnh khác, thay file đó bằng ảnh của bạn (`.png` hoặc `.jpg`) rồi chạy lại `./build.sh --install`.

### 2. Cấp quyền

Lần đầu mở app, vào **System Settings → Privacy & Security** và bật **Tabby** ở:

| Quyền | Dùng cho |
|---|---|
| **Accessibility** | ⌘Tab, cuộn mượt, tự dán clipboard |
| **Screen & System Audio Recording** | Ảnh xem trước cửa sổ trong ⌘Tab. Bật xong chọn **Quit & Reopen** |
| **Automation** (macOS tự hỏi) | Đọc bài đang phát từ Spotify / Music / trình duyệt. Chọn **Allow** |

### 3. Kết nối Claude Code (tuỳ chọn)

Mở **Cài đặt → Claude Code → Cài vào ~/.claude**.
- Thao tác này thêm hooks và statusLine vào `~/.claude/settings.json`. Bản sao lưu nằm ở `settings.json.tabby-backup`.
- statusLine cũ của bạn (nếu có) vẫn được chạy nối tiếp.
- Mở lại các phiên Claude Code để nạp hooks.
- Phần % token cần tài khoản claude.ai **Pro / Max**.

### 4. Điều khiển YouTube chính xác (tuỳ chọn)

Để nút ⏯ ⏭ điều khiển đúng video YouTube khi đang mở cùng Spotify, bật:
- **Chrome:** View → Developer → **Allow JavaScript from Apple Events**
- **Safari:** Settings → Advanced → *Show features for web developers*, rồi Develop → **Allow JavaScript from Apple Events**

---

## Sử dụng

- Tabby **không có icon ở Dock**, chỉ có icon trên thanh menu. Bấm icon đó để mở Lịch sử clipboard, Tai thỏ, Cài đặt hoặc Thoát.
- Mở lại app từ Spotlight / Launchpad khi đang chạy thì cửa sổ **Cài đặt** hiện ra.
- Muốn tự chạy khi bật máy: **System Settings → General → Login Items → +** → chọn Tabby.

## Gỡ lỗi

| Hiện tượng | Cách xử lý |
|---|---|
| ⌘Tab chỉ hiện icon, không có ảnh | Bật quyền Ghi màn hình rồi Quit & Reopen Tabby |
| ⌘Tab không chạy | Bật quyền Accessibility. Nếu đã bật mà vẫn không chạy: xoá Tabby khỏi danh sách (nút −) rồi thêm lại |
| Tai thỏ không hiện token / yêu cầu của Claude | Cài hooks trong Cài đặt, rồi mở phiên Claude Code mới |
| Không nhận ra bài đang phát | Cho phép Tabby điều khiển Spotify / Chrome ở Privacy & Security → Automation |

Log chẩn đoán: `~/Library/Application Support/Tabby/debug.log`

## Cấu trúc code

```
Sources/Tabby/
  main.swift              3 chế độ: app / --hook / --statusline
  WindowSwitcher.swift    event tap ⌘Tab, liệt kê cửa sổ (CGWindowList + AX), thumbnail (ScreenCaptureKit)
  SwitcherView.swift      giao diện lưới cửa sổ
  ClipboardStore.swift    theo dõi NSPasteboard, lưu ~/Library/Application Support/Tabby
  ClipboardPanel.swift    bảng lịch sử clipboard
  SmoothScroll.swift      chặn cuộn theo nấc rồi phát lại cuộn pixel có easing
  NotchController/View    panel tai thỏ + giao diện SwiftUI
  NowPlaying.swift        Spotify / Music (AppleScript), YouTube (CoreAudio + tab trình duyệt)
  ClaudeHub.swift         trạng thái phiên Claude, yêu cầu chờ xác nhận, JSON trả lời hook
  AgentSocketServer.swift unix socket nhận sự kiện từ hook
  HookClient.swift        `Tabby --hook`
  StatusLineClient.swift  `Tabby --statusline`
  HookInstaller.swift     cài / gỡ hooks trong ~/.claude/settings.json
  Shortcut.swift          phím tắt tuỳ chỉnh
scripts/
  make_cert.sh                 tạo chứng chỉ ký code "Tabby Dev"
  make_icon_from_image.swift   tạo icon app + icon thanh menu từ một ảnh
  make_icon.swift              icon mặc định khi không có ảnh riêng
```

## Ghi công

- Ý tưởng từ [AltTab](https://github.com/lwouis/alt-tab-macos) và Figghost.
- Ảnh icon: chibi Taliyah (nhân vật của *League of Legends*, © Riot Games), dùng cho mục đích cá nhân, phi thương mại.

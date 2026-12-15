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
- Cửa sổ chặn chụp màn hình (app bảo mật, video có bản quyền…) và cửa sổ đã minimize từ trước khi Tabby chạy (hoặc trước khi Tabby khởi động lại) sẽ hiện icon app thay cho ảnh. Mở cửa sổ đó lên một lần là có ảnh.
- Thao tác ngay trong switcher (vẫn giữ ⌘):

  | Phím | Tác dụng |
  |---|---|
  | `W` | Đóng cửa sổ |
  | `M` | Thu nhỏ (minimize) |
  | `Q` | Thoát app |
  | `F` | **Force Quit**: buộc thoát app bị treo |

  Các thao tác này cũng có nút tròn trên ô đang chọn.
- Hỗ trợ app Java như JetBrains Rider, DataGrip.

### 🧩 Chia cửa sổ

Xếp nhanh cửa sổ thành nửa màn hình, ¼ màn hình hoặc toàn màn hình, kiểu Windows. Có **2 cách**, cách nào cũng tác động lên **cửa sổ đang dùng**.

**Cách 1: Kéo bằng chuột (dễ nhất)**

1. **Nắm thanh tiêu đề** của cửa sổ (dải trên cùng, chỗ có 3 nút đỏ / vàng / xanh) rồi kéo.
2. Kéo **chuột chạm hẳn vào mép màn hình**:

   ```
   ┌───────────────┬───────────────┐
   │ góc trên trái │ góc trên phải │   kéo chạm MÉP TRÊN       → toàn màn hình
   │      ¼        │      ¼        │
   ├── MÉP TRÁI ───┼─── MÉP PHẢI ──┤   kéo chạm mép trái / phải → nửa màn hình
   │      ¼        │      ¼        │
   │ góc dưới trái │ góc dưới phải │   kéo vào 4 góc            → ¼ màn hình
   └───────────────┴───────────────┘
   ```

3. Màn hình hiện một **khung mờ có viền màu**, đó là vị trí cửa sổ sắp nằm.
4. **Thả chuột** thì cửa sổ tự khớp vào khung. Muốn huỷ thì kéo chuột ra khỏi mép trước khi thả.

**Cách 2: Phím tắt.** Giữ **Control `⌃`** + **Option `⌥`** cùng lúc, rồi nhấn thêm:

| Nhấn thêm | Cửa sổ thành | Nhấn thêm | Cửa sổ thành |
|---|---|---|---|
| `←` | Nửa **trái** | `U` | Góc trên trái |
| `→` | Nửa **phải** | `I` | Góc trên phải |
| `↑` | Nửa trên | `J` | Góc dưới trái |
| `↓` | Nửa dưới | `K` | Góc dưới phải |
| `Return ↩` | **Toàn màn hình** | `C` | Căn giữa |
| `Delete ⌫` | **Trả về kích thước cũ** | | |

> Mẹo: `U I J K` nằm thành hình vuông trên bàn phím, ứng với 4 góc màn hình.

**Ví dụ: code bên trái, trình duyệt bên phải.** Bấm vào cửa sổ code, nhấn `⌃⌥←`. Bấm vào trình duyệt, nhấn `⌃⌥→`.

**Không chạy?**
- Kiểm tra **Cài đặt → Chia cửa sổ**: bật *Phím tắt* và *Kéo cửa sổ ra mép*. Tabby cần quyền **Accessibility**.
- Tắt các app chia cửa sổ khác (Rectangle, Magnet…) nếu chúng dùng cùng phím tắt.
- Một số cửa sổ có kích thước cố định (hộp thoại, cửa sổ cài đặt) sẽ không co giãn được, đó là bình thường.

### 📋 Lịch sử clipboard (`⌘⇧V`)
- Lưu text, ảnh, file đã copy. Bỏ qua mật khẩu copy từ trình quản lý mật khẩu.
- Có ô tìm kiếm. `↵` để dán vào app đang dùng, `⌘1–9` để dán nhanh, `⌘P` để ghim, `⌘⌫` để xoá.
- Mục đã ghim luôn nằm trên cùng và không bị xoá khi danh sách đầy.
- Mặc định **chỉ lưu khi bạn bấm ⌘C / ⌘X** (hoặc chụp màn hình vào clipboard), nên không bị lẫn những thứ do bôi đen tự copy hay app tự ghi. Copy bằng chuột phải sẽ không được lưu, tắt tuỳ chọn này trong Cài đặt nếu cần.
- Chuột phải vào một mục → **"Không lưu từ app này nữa"** để chặn hẳn một app.
- Tuỳ chỉnh được phím tắt, số mục tối đa (50–2000) và chế độ tự dán.

### 🖱️ Cuộn mượt cho chuột thường
- Chuột có bánh xe cuộn sẽ cuộn mượt như trackpad. Chỉnh được bước cuộn, độ mượt và chiều cuộn.
- Trackpad và Magic Mouse giữ nguyên như cũ.

### 🏝️ Tai thỏ (Dynamic Island)
Khối đen ở giữa mép trên màn hình, trên MacBook có notch thì nằm ngay ở notch. **Rê chuột vào** hoặc nhấn `⌃⌥N` để mở rộng.

- **Khi thu gọn**: hiện `Thứ Tư 09/12/2026 15:33`. Khối đen ôm vừa dòng chữ, khi có hoạt động thì giãn ra hai bên để hiện:
  - linh vật Claude khi Claude đang làm việc, kèm % token
  - thumbnail bài nhạc hoặc video đang phát, kèm sóng nhạc
  - icon app kèm **+N** khi có tin nhắn mới (nháy vài giây)
  - icon 🎙 khi có app đang dùng micro
  - icon tai nghe kèm % pin khi thiết bị Bluetooth vừa kết nối
- **Tab 🏠 Trang chủ**: giờ, ngày và các nguồn nhạc đang phát.
- **Tab 🎵 Nhạc**: ảnh bìa hoặc thumbnail lớn, tiến độ, nút ⏮ ⏯ ⏭.
  - Hỗ trợ **Spotify**, **Apple Music** và **YouTube** trên Chrome, Safari, Edge, Brave, Arc.
  - **Nghe nhiều nguồn cùng lúc** (vd. Spotify + YouTube): mỗi nguồn có thẻ và nút điều khiển riêng.
- **Tab 📊 Hệ thống**: **CPU** và **RAM** dạng vòng đo màu (xanh → vàng → đỏ), biểu đồ CPU 1 phút gần nhất kèm mức đỉnh, **pin Mac** (máy có pin).
- **Tab ⛅ Thời tiết**: nhiệt độ hiện tại, mô tả, cao / thấp, độ ẩm, nền đổi màu theo ngày / đêm / mưa, **dự báo 6 giờ tới** và **3 ngày tới** (thanh nhiệt độ, % khả năng mưa).
  - Khi không phát nhạc, **Trang chủ** cũng hiện thời tiết và CPU / RAM gọn.
  - Thời tiết lấy từ [Open-Meteo](https://open-meteo.com) (miễn phí). Vị trí tự đoán theo mạng, hoặc tự nhập thành phố trong Cài đặt.
- **Tab ✱ Claude**: % token đã dùng của **phiên 5 giờ** và **tuần**, context, chi phí, trạng thái từng phiên Claude Code.

### 🎧 Thiết bị & thông báo (tab 🎧 trên tai thỏ)
- **Pin Bluetooth**: AirPods (tai trái, tai phải, hộp sạc), Magic Mouse, Magic Keyboard, Magic Trackpad và các thiết bị báo pin khác. Khi một thiết bị vừa kết nối, tai thỏ hiện icon kèm % pin trong vài giây.
- **Tin chưa đọc**: đọc số badge đỏ trên Dock của Zalo, Messenger, Slack, Teams, Telegram, Discord, Mail… Bấm vào để mở app. Có thể bật hiện badge cho mọi app.
  - Mặc định tai thỏ thu gọn **chỉ nháy khi có tin mới** (icon app + "+N" trong 4 giây), không hiện con số thường trực.
  - Đổi trong Cài đặt: *Không hiện / Chỉ khi có tin mới / Luôn hiện số tin*.
- **Đang dùng micro**: icon mic cam trên tai thỏ khi có app thu âm (Meet, Zoom, Teams, Discord voice…).
- Không có gì thì tự ẩn. Bật / tắt từng mục trong Cài đặt.

### 🤖 Claude Code trên tai thỏ
- Khi Claude **xin quyền** (chạy lệnh, sửa file…), tai thỏ tự mở với nút **Cho phép / Luôn cho phép / Từ chối**.
- Khi Claude **hỏi bạn** (AskUserQuestion), bấm chọn đáp án ngay trên tai thỏ.
- Linh vật pixel của Claude nhún nhảy khi Claude đang làm việc.
- Tai thỏ không lưu và không hiện nội dung câu hỏi hay câu trả lời của Claude.
- Không trả lời trong thời gian chờ (mặc định 90 giây), hoặc Tabby không chạy, thì Claude Code hỏi trong terminal như bình thường.

---

## Cài đặt

Yêu cầu: **macOS 14 (Sonoma) trở lên**, chạy được cả Apple Silicon lẫn Intel.

### 1. Cài bằng một dòng lệnh

Mở **Terminal** và dán:

```bash
curl -fsSL https://raw.githubusercontent.com/huysonny/Tabby/main/install.sh | bash
```

Script tải bản mới nhất, cài vào **/Applications/Tabby.app** rồi mở app. Muốn **cập nhật**, chạy lại đúng lệnh này.

**Hoặc dùng Homebrew:**

```bash
brew trust huysonny/tabby && brew install --cask huysonny/tabby/tabby
```

- Cập nhật: `brew upgrade --cask huysonny/tabby/tabby`
- Gỡ: `brew uninstall --cask huysonny/tabby/tabby` (thêm `--zap` để xoá luôn dữ liệu)

> Lệnh `brew trust` là bước bảo mật bắt buộc của Homebrew với tap ngoài kho chính thức. Phải ghi đầy đủ `huysonny/tabby/tabby`, vì `brew install --cask tabby` sẽ cài **Tabby terminal**, một app khác trùng tên.

<details>
<summary>Tải file .zip thủ công / tự build từ mã nguồn</summary>

**Tải sẵn:** vào [Releases](https://github.com/huysonny/Tabby/releases), tải `Tabby-x.y.z.zip`, giải nén rồi kéo `Tabby.app` vào Applications. Sau đó chạy lệnh sau một lần để macOS không chặn (app chưa được Apple notarize):

```bash
xattr -dr com.apple.quarantine /Applications/Tabby.app
```

**Tự build** (cần Command Line Tools: `xcode-select --install`):

```bash
git clone https://github.com/huysonny/Tabby.git
cd Tabby
./scripts/make_cert.sh      # chỉ chạy 1 lần: tạo chứng chỉ ký để macOS nhớ quyền qua các lần build
./build.sh --install        # build rồi cài vào /Applications/Tabby.app và mở app
```

Icon app và icon thanh menu được tạo tự động từ `Resources/custom-icon.jpg`. Muốn đổi, thay file đó bằng ảnh của bạn (`.png` hoặc `.jpg`) rồi chạy lại `./build.sh --install`.

**Phát hành bản mới:** `./scripts/release.sh X.Y.Z` tạo `build/Tabby-X.Y.Z.zip` (universal) và in sha256. Đăng file zip lên GitHub Releases với tag `vX.Y.Z`, rồi cập nhật `version` và `sha256` trong [homebrew-tabby](https://github.com/huysonny/homebrew-tabby/blob/main/Casks/tabby.rb). Người dùng bản 0.3.0 trở lên sẽ được Tabby báo cập nhật.

</details>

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

- **Mở cùng máy**: bật trong **Cài đặt → Chung → Mở Tabby cùng máy**.
- Tabby **không có icon ở Dock**, chỉ có icon trên thanh menu. Bấm icon đó để mở Lịch sử clipboard, Tai thỏ, Cài đặt, **Kiểm tra cập nhật…** hoặc Thoát.
- Mở lại app từ Spotlight / Launchpad khi đang chạy thì cửa sổ **Cài đặt** hiện ra.

### Phím tắt

| Phím | Tác dụng |
|---|---|
| giữ `⌘` + `Tab` (hoặc `⌥` + `Tab`) | Chuyển cửa sổ. Khi đang giữ: `W` đóng, `M` thu nhỏ, `Q` thoát, `F` buộc thoát |
| `⌘⇧V` | Lịch sử clipboard |
| `⌃⌥N` | Mở / đóng tai thỏ |
| `⌃⌥` + `←` `→` `↑` `↓` `↩` `C` `U` `I` `J` `K` `⌫` | Chia cửa sổ (xem bảng ở trên) |

Phím tắt clipboard và tai thỏ đổi được trong **Cài đặt**: bấm vào ô phím tắt rồi nhấn tổ hợp mới.

### Tự cập nhật

Từ bản **0.3.0**, Tabby tự kiểm tra bản mới trên GitHub lúc mở app và cứ 6 tiếng một lần. Có bản mới thì hiện hộp thoại kèm danh sách thay đổi:
- **Cập nhật ngay**: tự tải, thay app và mở lại.
- **Để sau**: 24 tiếng sau nhắc lại.
- **Bỏ qua bản này**: không nhắc bản đó nữa.

Tắt trong **Cài đặt → Cập nhật**. Kiểm tra thủ công: menu thanh menu → **Kiểm tra cập nhật…**

### Cài đặt khác
- **Ẩn tai thỏ khi chụp / quay màn hình** (mặc định bật): ảnh chụp và video quay màn hình không có tai thỏ.
- Bật / tắt từng tính năng: switcher, chia cửa sổ (phím tắt / kéo ra mép), ảnh xem trước, clipboard, cuộn mượt, tai thỏ, tin chưa đọc, micro, pin Bluetooth, CPU, RAM, thời tiết.

## Gỡ lỗi

| Hiện tượng | Cách xử lý |
|---|---|
| ⌘Tab chỉ hiện icon, không có ảnh | Bật quyền Ghi màn hình rồi Quit & Reopen Tabby |
| ⌘Tab không chạy | Bật quyền Accessibility. Nếu đã bật mà vẫn không chạy: xoá Tabby khỏi danh sách (nút −) rồi thêm lại |
| Tai thỏ không hiện token / yêu cầu của Claude | Cài hooks trong Cài đặt, rồi mở phiên Claude Code mới |
| Không nhận ra bài đang phát | Cho phép Tabby điều khiển Spotify / Chrome ở Privacy & Security → Automation |
| Không thấy tin chưa đọc | Cần quyền Accessibility (Tabby đọc badge trên Dock). Kiểm tra lựa chọn *Khi tai thỏ thu gọn* trong Cài đặt |
| Không thấy pin AirPods | AirPods phải đang kết nối với Mac (không phải iPhone). Mở tab 🎧 để làm mới ngay |
| Không thấy icon trên thanh menu | Thanh menu hết chỗ, hoặc bị app ẩn icon (Bartender, Ice…) giấu đi |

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
  DeviceMonitor.swift     pin Bluetooth (system_profiler + ioreg), badge Dock (Accessibility), app dùng micro (CoreAudio)
  Updater.swift           kiểm tra GitHub Releases, hỏi, tải và thay app
  WindowSnapper.swift     chia cửa sổ: phím tắt + kéo ra mép (AX), khung xem trước
  SystemStats.swift       CPU (host_statistics), RAM (vm_statistics64), pin Mac (IOKit)
  Weather.swift           Open-Meteo + đoán vị trí theo IP
  NotchWidgets.swift      vòng đo, biểu đồ, thẻ thời tiết, tab Hệ thống + tab Thời tiết
  ClaudeHub.swift         trạng thái phiên Claude, yêu cầu chờ xác nhận, JSON trả lời hook
  AgentSocketServer.swift unix socket nhận sự kiện từ hook
  HookClient.swift        `Tabby --hook`
  StatusLineClient.swift  `Tabby --statusline`
  HookInstaller.swift     cài / gỡ hooks trong ~/.claude/settings.json
  Shortcut.swift          phím tắt tuỳ chỉnh
  Settings.swift / SettingsView.swift   cài đặt (UserDefaults) và cửa sổ Cài đặt
  Log.swift               ~/Library/Application Support/Tabby/debug.log
install.sh                cài / cập nhật bằng curl
scripts/
  release.sh                   đóng gói bản phát hành universal (.zip + sha256)
  make_cert.sh                 tạo chứng chỉ ký code "Tabby Dev"
  make_icon_from_image.swift   tạo icon app + icon thanh menu từ một ảnh
  make_icon.swift              icon mặc định khi không có ảnh riêng
```

## Ghi công

- Ý tưởng từ [AltTab](https://github.com/lwouis/alt-tab-macos) và Figghost.
- Ảnh icon: chibi Taliyah (nhân vật của *League of Legends*, © Riot Games), dùng cho mục đích cá nhân, phi thương mại.

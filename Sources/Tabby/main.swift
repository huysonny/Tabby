import AppKit

// Cùng một binary chạy ở 3 chế độ:
//   Tabby                 -> app chạy nền (menu bar + notch + switcher + clipboard + scroll)
//   Tabby --hook          -> được Claude Code gọi làm hook, chuyển sự kiện vào app qua unix socket
//   Tabby --statusline    -> được Claude Code gọi làm statusLine, ghi lại token/usage cho notch
let arguments = CommandLine.arguments
if arguments.contains("--hook") {
    HookClient.run()
    exit(0)
}
if arguments.contains("--statusline") {
    StatusLineClient.run()
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

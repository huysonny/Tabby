import AppKit

// Cùng một binary chạy ở 3 chế độ:
//   GhostTab                 -> app chạy nền (menu bar + notch + switcher + clipboard + scroll)
//   GhostTab --hook          -> được Claude Code gọi làm hook, chuyển sự kiện vào app qua unix socket
//   GhostTab --statusline    -> được Claude Code gọi làm statusLine, ghi lại token/usage cho notch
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

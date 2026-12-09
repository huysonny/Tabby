// Vẽ icon 1024x1024 cho GhostTab: nền gradient + các thẻ cửa sổ xếp chồng.
import AppKit

let size = 1024.0
let out = CommandLine.arguments[1]
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let rect = NSRect(x: 0, y: 0, width: size, height: size).insetBy(dx: 100, dy: 100)
let bg = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
NSGradient(colors: [NSColor(red: 0.15, green: 0.12, blue: 0.35, alpha: 1), NSColor(red: 0.85, green: 0.47, blue: 0.34, alpha: 1)])!
    .draw(in: bg, angle: -60)

func card(_ r: NSRect, _ alpha: CGFloat) {
    NSColor.white.withAlphaComponent(alpha).setFill()
    NSBezierPath(roundedRect: r, xRadius: 36, yRadius: 36).fill()
}
card(NSRect(x: 210, y: 250, width: 420, height: 300), 0.25)
card(NSRect(x: 300, y: 330, width: 420, height: 300), 0.45)

if let sym = NSImage(systemSymbolName: "rectangle.stack.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(.init(pointSize: 360, weight: .bold).applying(.init(paletteColors: [.white]))) {
    let s = sym.size
    sym.draw(in: NSRect(x: 512 - s.width / 2 + 40, y: 512 - s.height / 2 + 20, width: s.width, height: s.height))
}
image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))

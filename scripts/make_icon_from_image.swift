// Tạo icon 1024x1024 từ một ảnh (vd. sticker): tách nền xám/trắng đồng màu ở mép ảnh,
// cắt sát nhân vật rồi đặt lên nền bo góc kiểu icon macOS.
// Dùng: swift make_icon_from_image.swift <ảnh vào> <png ra> [png icon thanh menu]
import AppKit

let input = CommandLine.arguments[1], output = CommandLine.arguments[2]
guard let src = NSImage(contentsOfFile: input), let cg = src.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("Không đọc được ảnh \(input)")
}
let w = cg.width, h = cg.height
var px = [UInt8](repeating: 0, count: w * h * 4)
let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

// Flood fill từ 4 mép: pixel xám trung tính (nền + bóng đổ) thành trong suốt, dừng ở viền trắng của sticker
func isBackground(_ i: Int) -> Bool {
    let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
    let mx = max(r, g, b), mn = min(r, g, b)
    return mx - mn < 10 && mx >= 200 && mx <= 252
}
var visited = [Bool](repeating: false, count: w * h)
var stack: [Int] = []
for x in 0..<w { stack.append(x); stack.append((h - 1) * w + x) }
for y in 0..<h { stack.append(y * w); stack.append(y * w + w - 1) }
while let p = stack.popLast() {
    if visited[p] { continue }
    visited[p] = true
    guard isBackground(p * 4) else { continue }
    px[p * 4] = 0; px[p * 4 + 1] = 0; px[p * 4 + 2] = 0; px[p * 4 + 3] = 0
    let x = p % w, y = p / w
    if x > 0 { stack.append(p - 1) }
    if x < w - 1 { stack.append(p + 1) }
    if y > 0 { stack.append(p - w) }
    if y < h - 1 { stack.append(p + w) }
}

// Khung bao phần còn lại
var minX = w, minY = h, maxX = 0, maxY = 0
for y in 0..<h { for x in 0..<w where px[(y * w + x) * 4 + 3] > 0 {
    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
} }
let cutout = ctx.makeImage()!.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))!

// Vẽ icon
let size = 1024.0
let out = NSImage(size: NSSize(width: size, height: size))
out.lockFocus()
let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
let bg = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
NSGradient(colors: [NSColor(red: 0.98, green: 0.86, blue: 0.62, alpha: 1), NSColor(red: 0.80, green: 0.42, blue: 0.27, alpha: 1)])!
    .draw(in: bg, angle: -70)
NSGraphicsContext.current?.saveGraphicsState()
bg.addClip()
let maxSide = 720.0
let scale = maxSide / Double(max(cutout.width, cutout.height))
let dw = Double(cutout.width) * scale, dh = Double(cutout.height) * scale
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
NSImage(cgImage: cutout, size: NSSize(width: dw, height: dh))
    .draw(in: NSRect(x: 512 - dw / 2, y: 512 - dh / 2 - 10, width: dw, height: dh))
NSGraphicsContext.current?.restoreGraphicsState()
out.unlockFocus()
let rep = NSBitmapImageRep(data: out.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Đã tạo \(output)")

// Icon thanh menu: chỉ nhân vật (nền trong suốt), cao 44px (@2x của 22pt)
if CommandLine.arguments.count > 3 {
    let menuOut = CommandLine.arguments[3]
    let mh = 44.0, mw = (Double(cutout.width) / Double(cutout.height) * mh).rounded()
    let rep2 = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(mw), pixelsHigh: Int(mh), bitsPerSample: 8,
                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep2)
    NSGraphicsContext.current?.imageInterpolation = .high
    NSImage(cgImage: cutout, size: NSSize(width: mw, height: mh)).draw(in: NSRect(x: 0, y: 0, width: mw, height: mh))
    NSGraphicsContext.restoreGraphicsState()
    try! rep2.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: menuOut))
    print("Đã tạo \(menuOut)")
}

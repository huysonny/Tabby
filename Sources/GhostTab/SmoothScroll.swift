import AppKit
import CoreGraphics
import QuartzCore

/// Cuộn mượt cho chuột thường: chặn sự kiện cuộn theo "nấc" và phát lại thành chuỗi cuộn pixel có easing.
/// Trackpad / Magic Mouse (cuộn liên tục) được giữ nguyên.
final class SmoothScroll {
    private var tap: CFMachPort?
    private var timer: Timer?
    private var remainingY: Double = 0
    private var remainingX: Double = 0
    private var lastTick = CACurrentMediaTime()
    private static let marker: Int64 = 0x6874_6774 // đánh dấu sự kiện do chính app tạo ra

    func start() {
        guard tap == nil else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
                                          callback: { _, type, event, refcon in
            let me = Unmanaged<SmoothScroll>.fromOpaque(refcon!).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }, userInfo: refcon) else {
            Log.write("GhostTab: không tạo được event tap cho smooth scroll")
            return
        }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        tap = nil
        timer?.invalidate(); timer = nil
        remainingX = 0; remainingY = 0
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        let s = Settings.shared
        guard s.smoothScrollEnabled,
              event.getIntegerValueField(.eventSourceUserData) != Self.marker,
              event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0
        else { return Unmanaged.passUnretained(event) }

        var dy = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
        var dx = Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis2))
        if dy == 0 && dx == 0 { return Unmanaged.passUnretained(event) }
        if event.flags.contains(.maskShift) && dx == 0 { dx = dy; dy = 0 }
        let sign: Double = s.scrollReverse ? -1 : 1

        // Đổi hướng thì bỏ phần còn lại để phản hồi ngay
        if dy != 0 && (remainingY * dy) < 0 { remainingY = 0 }
        if dx != 0 && (remainingX * dx) < 0 { remainingX = 0 }
        remainingY += dy * s.scrollStep * sign
        remainingX += dx * s.scrollStep * sign
        startTimer()
        return nil
    }

    private func startTimer() {
        guard timer == nil else { return }
        lastTick = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = now - lastTick
        lastTick = now
        // Easing hàm mũ: sau "duration" còn lại ~2% quãng đường
        let tau = max(Settings.shared.scrollDurationMs, 40) / 1000.0 / 4.0
        let k = 1 - exp(-dt / tau)
        var stepY = remainingY * k
        var stepX = remainingX * k
        if abs(remainingY) < 1 { stepY = remainingY }
        if abs(remainingX) < 1 { stepX = remainingX }
        let iy = Int32(stepY.rounded()), ix = Int32(stepX.rounded())
        remainingY -= Double(iy)
        remainingX -= Double(ix)
        if abs(remainingY) < 0.5 { remainingY = 0 }
        if abs(remainingX) < 0.5 { remainingX = 0 }

        if iy != 0 || ix != 0, let ev = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: iy, wheel2: ix, wheel3: 0) {
            ev.setIntegerValueField(.eventSourceUserData, value: Self.marker)
            ev.post(tap: .cgSessionEventTap)
        }
        if remainingY == 0 && remainingX == 0 { timer?.invalidate(); timer = nil }
    }
}

import Foundation
import Combine

/// Cài đặt của app, lưu trong UserDefaults.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var switcherEnabled: Bool { didSet { d.set(switcherEnabled, forKey: "switcherEnabled") } }
    @Published var switcherThumbnails: Bool { didSet { d.set(switcherThumbnails, forKey: "switcherThumbnails") } }

    @Published var clipboardEnabled: Bool { didSet { d.set(clipboardEnabled, forKey: "clipboardEnabled") } }
    @Published var clipboardLimit: Int { didSet { d.set(clipboardLimit, forKey: "clipboardLimit") } }
    @Published var clipboardAutoPaste: Bool { didSet { d.set(clipboardAutoPaste, forKey: "clipboardAutoPaste") } }

    @Published var smoothScrollEnabled: Bool { didSet { d.set(smoothScrollEnabled, forKey: "smoothScrollEnabled") } }
    @Published var scrollStep: Double { didSet { d.set(scrollStep, forKey: "scrollStep") } }
    @Published var scrollDurationMs: Double { didSet { d.set(scrollDurationMs, forKey: "scrollDurationMs") } }
    @Published var scrollReverse: Bool { didSet { d.set(scrollReverse, forKey: "scrollReverse") } }

    @Published var notchEnabled: Bool { didSet { d.set(notchEnabled, forKey: "notchEnabled") } }
    @Published var notchOpenOnHover: Bool { didSet { d.set(notchOpenOnHover, forKey: "notchOpenOnHover") } }
    @Published var notchOpenOnAsk: Bool { didSet { d.set(notchOpenOnAsk, forKey: "notchOpenOnAsk") } }
    @Published var notchHideInCapture: Bool { didSet { d.set(notchHideInCapture, forKey: "notchHideInCapture") } }
    @Published var approvalWaitSeconds: Int { didSet { d.set(approvalWaitSeconds, forKey: "approvalWaitSeconds") } }

    private init() {
        d.register(defaults: [
            "switcherEnabled": true,
            "switcherThumbnails": true,
            "clipboardEnabled": true,
            "clipboardLimit": 300,
            "clipboardAutoPaste": true,
            "smoothScrollEnabled": true,
            "scrollStep": 90.0,
            "scrollDurationMs": 260.0,
            "scrollReverse": false,
            "notchEnabled": true,
            "notchOpenOnHover": true,
            "notchOpenOnAsk": true,
            "notchHideInCapture": true,
            "approvalWaitSeconds": 90,
        ])
        switcherEnabled = d.bool(forKey: "switcherEnabled")
        switcherThumbnails = d.bool(forKey: "switcherThumbnails")
        clipboardEnabled = d.bool(forKey: "clipboardEnabled")
        clipboardLimit = d.integer(forKey: "clipboardLimit")
        clipboardAutoPaste = d.bool(forKey: "clipboardAutoPaste")
        smoothScrollEnabled = d.bool(forKey: "smoothScrollEnabled")
        scrollStep = d.double(forKey: "scrollStep")
        scrollDurationMs = d.double(forKey: "scrollDurationMs")
        scrollReverse = d.bool(forKey: "scrollReverse")
        notchEnabled = d.bool(forKey: "notchEnabled")
        notchOpenOnHover = d.bool(forKey: "notchOpenOnHover")
        notchOpenOnAsk = d.bool(forKey: "notchOpenOnAsk")
        notchHideInCapture = d.bool(forKey: "notchHideInCapture")
        approvalWaitSeconds = d.integer(forKey: "approvalWaitSeconds")
    }
}

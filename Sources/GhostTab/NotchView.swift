import SwiftUI

/// Hình tai thỏ: hai góc trên loe ra ôm vào menu bar, hai góc dưới bo tròn.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + topRadius, y: r.minY + topRadius), control: CGPoint(x: r.minX + topRadius, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + topRadius, y: r.maxY - bottomRadius))
        p.addQuadCurve(to: CGPoint(x: r.minX + topRadius + bottomRadius, y: r.maxY), control: CGPoint(x: r.minX + topRadius, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - topRadius - bottomRadius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - topRadius, y: r.maxY - bottomRadius), control: CGPoint(x: r.maxX - topRadius, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - topRadius, y: r.minY + topRadius))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - topRadius, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct NotchView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var hub: ClaudeHub
    @ObservedObject var nowPlaying: NowPlaying
    @ObservedObject var settings = Settings.shared

    private var activity: Bool {
        !hub.pending.isEmpty || hub.isWorking || model.flashDone || nowPlaying.track?.isPlaying == true
    }

    /// Ngày bên trái, giờ bên phải (hai bên notch / khối đen).
    private var showSides: Bool { activity || settings.notchShowClock }

    var body: some View {
        let size = model.expanded ? NotchModel.expandedSize : model.collapsedSize(activity: showSides)
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                NotchShape(topRadius: model.expanded ? 14 : 6, bottomRadius: model.expanded ? 26 : 12)
                    .fill(Color.black)
                if model.expanded {
                    ExpandedContent(model: model, hub: hub, nowPlaying: nowPlaying)
                        .padding(.horizontal, 28)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else if showSides || settings.notchShowClock {
                    CollapsedContent(model: model, hub: hub, nowPlaying: nowPlaying, showClock: settings.notchShowClock)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width + 12, height: size.height)
            .clipped()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: showSides)
    }
}

// MARK: - Thu gọn

private struct CollapsedContent: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var hub: ClaudeHub
    @ObservedObject var nowPlaying: NowPlaying
    let showClock: Bool

    private var activity: Bool {
        !hub.pending.isEmpty || hub.isWorking || model.flashDone || nowPlaying.track?.isPlaying == true
    }

    var body: some View {
        HStack(spacing: 0) {
            leading.frame(width: NotchModel.sideWidth, alignment: .leading)
            Spacer(minLength: 0)
            // Không có notch thật: hiện đủ "Thứ Tư 09/12/2026 15:33" ở giữa
            if showClock && !model.hasNotch {
                clock { "\(Self.dateText($0, year: true)) \(Self.timeText($0))" }.fixedSize()
            }
            Spacer(minLength: 0)
            trailing.frame(width: NotchModel.sideWidth, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: model.notchSize.height)
    }

    @ViewBuilder private var leading: some View {
        if !hub.pending.isEmpty {
            Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(.orange).symbolEffect(.pulse)
        } else if hub.isWorking {
            ClaudeSpark(animating: true).frame(width: 24, height: 17)
        } else if model.flashDone {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        } else if !nowPlaying.playing.isEmpty {
            // Thumbnail nhỏ của từng nguồn đang phát (YouTube 16:9, Spotify vuông) + logo ở góc
            let h = max(16, model.notchSize.height - 8)
            HStack(spacing: 5) {
                ForEach(nowPlaying.playing.prefix(2)) { t in
                    ArtworkView(url: t.artworkURL, source: t.source, cornerRadius: 4)
                        .frame(width: t.source == .youtube ? h * 16 / 9 : h, height: h)
                        .overlay(alignment: .bottomTrailing) {
                            MediaSourceIcon(source: t.source).frame(width: 10, height: 10).offset(x: 3, y: 3)
                        }
                }
            }
        } else if showClock && model.hasNotch {
            clock { Self.dateText($0, year: false) }
        }
    }

    private static let weekdays = ["Chủ Nhật", "Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy"]

    /// "Thứ Tư 09/12/2026" (hoặc "Thứ Tư 09/12" khi year = false)
    static func dateText(_ d: Date, year: Bool) -> String {
        let c = Calendar.current.dateComponents([.weekday, .day, .month, .year], from: d)
        let wd = weekdays[((c.weekday ?? 1) - 1) % 7]
        let day = String(format: "%02d/%02d", c.day ?? 1, c.month ?? 1)
        return year ? "\(wd) \(day)/\(c.year ?? 2026)" : "\(wd) \(day)"
    }

    static func timeText(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    private func clock(_ text: @escaping (Date) -> String) -> some View {
        TimelineView(.everyMinute) { ctx in
            Text(text(ctx.date))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder private var trailing: some View {
        if let w = hub.usage?.fiveHour, hub.isWorking || !hub.pending.isEmpty || model.flashDone {
            Text("\(Int(w.usedPercentage))%").font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(UsageColor.color(w.usedPercentage))
        } else if nowPlaying.track?.isPlaying == true {
            Equalizer().frame(width: 16, height: 12)
        } else if showClock && model.hasNotch {
            clock { Self.timeText($0) }
        }
    }
}

// MARK: - Mở rộng

private struct ExpandedContent: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var hub: ClaudeHub
    @ObservedObject var nowPlaying: NowPlaying

    var body: some View {
        VStack(spacing: 10) {
            header.frame(height: max(model.notchSize.height, 28))
            Group {
                if let req = hub.pending.first {
                    PendingCard(req: req, hub: hub, more: hub.pending.count - 1)
                } else {
                    switch model.page {
                    case .home: HomePage(hub: hub, nowPlaying: nowPlaying)
                    case .media: MediaPage(nowPlaying: nowPlaying)
                    case .claude: ClaudePage(hub: hub)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.bottom, 16)
        .foregroundStyle(.white)
    }

    private var header: some View {
        HStack(spacing: 14) {
            ForEach(NotchModel.Page.allCases, id: \.self) { p in
                Button { model.page = p } label: {
                    Image(systemName: p == .home ? "house.fill" : p == .media ? "music.note" : "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(model.page == p ? .white : .gray)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: model.hasNotch ? model.notchSize.width : 20)
            UsagePills(usage: hub.usage)
        }
        .padding(.horizontal, 6)
    }
}

private struct HomePage: View {
    @ObservedObject var hub: ClaudeHub
    @ObservedObject var nowPlaying: NowPlaying

    var body: some View {
        HStack(spacing: 18) {
            if let t = nowPlaying.track {
                MediaCard(track: t, nowPlaying: nowPlaying)
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ctx.date, format: .dateTime.hour().minute())
                            .font(.system(size: 40, weight: .semibold, design: .rounded))
                        Text(ctx.date, format: .dateTime.weekday(.wide).day().month(.wide))
                            .font(.callout).foregroundStyle(.gray)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider().overlay(Color.white.opacity(0.15))
            SessionList(hub: hub, limit: 3).frame(width: 230)
        }
    }
}

private struct ClaudePage: View {
    @ObservedObject var hub: ClaudeHub

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                UsageBar(title: "Phiên 5 giờ", window: hub.usage?.fiveHour)
                UsageBar(title: "Tuần (7 ngày)", window: hub.usage?.sevenDay)
                if let s = hub.usage?.sessions.values.max(by: { $0.updated < $1.updated }) {
                    HStack(spacing: 12) {
                        if let m = s.model { Label(m, systemImage: "cpu") }
                        if let c = s.contextPercentage { Label("Context \(Int(c))%", systemImage: "text.alignleft") }
                        if let cost = s.costUSD { Label(String(format: "$%.2f", cost), systemImage: "dollarsign.circle") }
                    }
                    .font(.caption).foregroundStyle(.gray)
                }
                if hub.usage == nil {
                    Text("Chưa có dữ liệu. Hãy cài Claude hooks trong Cài đặt rồi gửi một tin nhắn cho Claude.")
                        .font(.caption).foregroundStyle(.gray)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            SessionList(hub: hub, limit: 4).frame(width: 230)
        }
    }
}

// MARK: - Thẻ xác nhận / câu hỏi

private struct PendingCard: View {
    @ObservedObject var req: PendingRequest
    let hub: ClaudeHub
    let more: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ClaudeSpark(animating: false).frame(width: 20, height: 14)
                Text("Claude · \(req.project)").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                Spacer()
                if more > 0 { Text("+\(more) yêu cầu khác").font(.caption2).foregroundStyle(.gray) }
                Button("Trả lời trong terminal") { hub.defer_(req) }.buttonStyle(.plain).font(.caption2).foregroundStyle(.gray)
            }
            switch req.kind {
            case let .permission(tool, summary, detail, suggestions):
                permission(tool: tool, summary: summary, detail: detail, canAlways: !suggestions.isEmpty)
            case let .question(qs):
                questions(qs)
            }
        }
    }

    private func permission(tool: String, summary: String, detail: String?, canAlways: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(summary) (\(tool))?").font(.system(size: 15, weight: .semibold))
            if let detail {
                ScrollView {
                    Text(detail).font(.system(size: 12, design: .monospaced)).foregroundStyle(Color(white: 0.85))
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
                .frame(maxHeight: 64)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))
            }
            HStack(spacing: 8) {
                Spacer()
                NotchButton(title: "Từ chối", color: .red.opacity(0.85)) { hub.deny(req) }
                if canAlways { NotchButton(title: "Luôn cho phép", color: .white.opacity(0.18)) { hub.allow(req, always: true) } }
                NotchButton(title: "Cho phép", color: .green.opacity(0.85)) { hub.allow(req) }
            }
        }
    }

    private func questions(_ qs: [ClaudeQuestion]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(qs) { q in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(q.question).font(.system(size: 14, weight: .semibold))
                            FlowRow(spacing: 6) {
                                ForEach(q.options, id: \.self) { o in
                                    let on = req.answers[q.question]?.contains(o.label) == true
                                    Button { hub.toggle(req, question: q, option: o.label) } label: {
                                        Text(o.label).font(.system(size: 12, weight: .medium))
                                            .padding(.horizontal, 10).padding(.vertical, 5)
                                            .background(Capsule().fill(on ? Color.orange : Color.white.opacity(0.12)))
                                    }
                                    .buttonStyle(.plain)
                                    .help(o.description ?? "")
                                }
                            }
                        }
                    }
                }
            }
            if qs.count > 1 || qs.contains(where: \.multiSelect) {
                HStack {
                    Spacer()
                    NotchButton(title: "Gửi trả lời", color: .orange) { hub.submitAnswers(req) }
                }
            }
        }
    }
}

// MARK: - Thành phần nhỏ

private struct SessionList: View {
    @ObservedObject var hub: ClaudeHub
    let limit: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Claude Code").font(.caption.weight(.semibold)).foregroundStyle(.gray)
            let list = Array(hub.activeSessions.prefix(limit))
            if list.isEmpty {
                Text("Không có phiên nào đang chạy").font(.caption).foregroundStyle(.gray)
            }
            ForEach(list) { s in
                HStack(spacing: 8) {
                    statusIcon(s.status).frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.project).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Text(s.lastMessage ?? s.lastPrompt ?? "").font(.system(size: 10)).foregroundStyle(.gray).lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder func statusIcon(_ st: ClaudeSession.Status) -> some View {
        switch st {
        case .working: ClaudeSpark(animating: true).frame(width: 16, height: 11)
        case .waiting: Image(systemName: "hand.raised.fill").foregroundStyle(.orange).font(.system(size: 10))
        case .idle: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 10))
        case .failed: Image(systemName: "xmark.octagon.fill").foregroundStyle(.red).font(.system(size: 10))
        }
    }
}

/// Ảnh bìa: YouTube 16:9 (thumbnail video), Spotify / Music vuông. Có logo nguồn phát ở góc.
private struct MediaArtwork: View {
    let track: NowPlaying.Track
    let height: CGFloat

    var width: CGFloat { track.source == .youtube ? height * 16 / 9 : height }

    var body: some View {
        ArtworkView(url: track.artworkURL, source: track.source)
            .frame(width: width, height: height)
            .overlay(alignment: .bottomTrailing) {
                MediaSourceIcon(source: track.source)
                    .frame(width: height * 0.26, height: height * 0.26)
                    .shadow(color: .black.opacity(0.5), radius: 3)
                    .padding(4)
            }
            .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
    }
}

/// Thẻ nhạc nhỏ ở trang chủ.
private struct MediaCard: View {
    let track: NowPlaying.Track
    @ObservedObject var nowPlaying: NowPlaying

    var body: some View {
        HStack(spacing: 14) {
            MediaArtwork(track: track, height: 84)
            VStack(alignment: .leading, spacing: 6) {
                Text(track.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                Text(track.artist).font(.caption).foregroundStyle(.gray).lineLimit(1)
                MediaControls(track: track, nowPlaying: nowPlaying, size: 15)
                if nowPlaying.tracks.count > 1 {
                    HStack(spacing: 4) {
                        ForEach(nowPlaying.tracks.dropFirst()) { MediaSourceIcon(source: $0.source).frame(width: 12, height: 10) }
                        Text("+\(nowPlaying.tracks.count - 1) nguồn khác · xem tab 🎵").font(.caption2).foregroundStyle(.gray)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Tab "Nhạc": ảnh lớn, nền mờ theo ảnh bìa, nút điều khiển to.
private struct MediaPage: View {
    @ObservedObject var nowPlaying: NowPlaying

    var body: some View {
        if nowPlaying.tracks.count > 1 {
            VStack(spacing: 8) {
                ForEach(nowPlaying.tracks) { compactRow($0) }
            }
        } else if let track = nowPlaying.track {
            HStack(spacing: 20) {
                MediaArtwork(track: track, height: 128)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        MediaSourceIcon(source: track.source).frame(width: 16, height: 14)
                        Text(track.source == .youtube ? "YouTube" : track.player)
                            .font(.caption.weight(.semibold)).foregroundStyle(.gray)
                        if !track.isPlaying { Text("· Đã tạm dừng").font(.caption).foregroundStyle(.gray) }
                    }
                    Text(track.title).font(.system(size: 17, weight: .bold)).lineLimit(2)
                    if track.source != .youtube {
                        Text(track.artist).font(.callout).foregroundStyle(.gray).lineLimit(1)
                    }
                    if track.duration > 0 {
                        VStack(spacing: 3) {
                            ProgressView(value: min(track.position, track.duration), total: track.duration).tint(.white)
                            HStack {
                                Text(Self.time(track.position)); Spacer(); Text(Self.time(track.duration))
                            }
                            .font(.system(size: 10, design: .monospaced)).foregroundStyle(.gray)
                        }
                    }
                    MediaControls(track: track, nowPlaying: nowPlaying, size: 22)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(
                ArtworkView(url: track.artworkURL, source: track.source)
                    .blur(radius: 40).opacity(0.35)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            )
        } else {
            VStack(spacing: 8) {
                Image(systemName: "music.note.list").font(.system(size: 28)).foregroundStyle(.gray)
                Text("Không có gì đang phát").font(.callout).foregroundStyle(.gray)
                Text("Mở Spotify, Apple Music hoặc YouTube trên trình duyệt").font(.caption).foregroundStyle(.gray.opacity(0.7))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    static func time(_ t: Double) -> String {
        guard t.isFinite, t >= 0 else { return "0:00" }
        let s = Int(t)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// Một dòng gọn cho mỗi nguồn khi đang có nhiều nguồn cùng lúc.
    private func compactRow(_ t: NowPlaying.Track) -> some View {
        HStack(spacing: 12) {
            MediaArtwork(track: t, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(t.source == .youtube ? "YouTube" : t.player).font(.caption2.weight(.semibold)).foregroundStyle(.gray)
                    if t.isPlaying { Image(systemName: "waveform").font(.caption2).foregroundStyle(.green) }
                    else { Text("· Đã tạm dừng").font(.caption2).foregroundStyle(.gray) }
                }
                Text(t.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if t.duration > 0 {
                    ProgressView(value: min(t.position, t.duration), total: t.duration).tint(.white).controlSize(.mini)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MediaControls(track: t, nowPlaying: nowPlaying, size: 15)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(
            ZStack {
                ArtworkView(url: t.artworkURL, source: t.source).blur(radius: 30).opacity(0.3)
                Color.white.opacity(0.04)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        )
    }
}

private struct MediaControls: View {
    let track: NowPlaying.Track
    let nowPlaying: NowPlaying
    let size: CGFloat

    var body: some View {
        HStack(spacing: size * 1.4) {
            button("backward.fill", size) { nowPlaying.previous(track) }
            button(track.isPlaying ? "pause.circle.fill" : "play.circle.fill", size * 1.6) { nowPlaying.playPause(track) }
            button("forward.fill", size) { nowPlaying.next(track) }
        }
    }

    private func button(_ name: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: size)).contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
    }
}

/// Icon nguồn phát: Spotify / Apple Music lấy từ app trên máy, YouTube vẽ logo đỏ.
struct MediaSourceIcon: View {
    let source: NowPlaying.Source

    private static func appIcon(_ bundle: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
    private static let spotify = appIcon("com.spotify.client")
    private static let music = appIcon("com.apple.Music")

    var body: some View {
        switch source {
        case .youtube:
            GeometryReader { g in
                let w = min(g.size.width, g.size.height * 1.42), h = w / 1.42
                ZStack {
                    RoundedRectangle(cornerRadius: h * 0.28, style: .continuous).fill(Color(red: 1, green: 0, blue: 0))
                    Triangle().fill(.white).frame(width: h * 0.38, height: h * 0.44).offset(x: h * 0.04)
                }
                .frame(width: w, height: h)
                .position(x: g.size.width / 2, y: g.size.height / 2)
            }
        case .spotify:
            if let i = Self.spotify { Image(nsImage: i).resizable().aspectRatio(contentMode: .fit) }
            else { fallback("music.note", Color(red: 0.12, green: 0.84, blue: 0.38)) }
        case .music:
            if let i = Self.music { Image(nsImage: i).resizable().aspectRatio(contentMode: .fit) }
            else { fallback("music.note", .pink) }
        }
    }

    private func fallback(_ symbol: String, _ color: Color) -> some View {
        ZStack {
            Circle().fill(color)
            Image(systemName: symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
        }
    }
}

private struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

private struct ArtworkView: View {
    let url: URL?
    var source: NowPlaying.Source = .music
    var cornerRadius: CGFloat = 8
    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { img in img.resizable().aspectRatio(contentMode: .fill) } placeholder: { placeholder }
            } else { placeholder }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
    @ViewBuilder private var placeholder: some View {
        if source == .youtube {
            ZStack {
                Color.white.opacity(0.08)
                MediaSourceIcon(source: .youtube).padding(18)
            }
        } else {
            ZStack {
                LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note").foregroundStyle(.white)
            }
        }
    }
}

struct UsagePills: View {
    let usage: ClaudeUsage?
    var body: some View {
        HStack(spacing: 6) {
            if let w = usage?.fiveHour { pill("5h", w.usedPercentage) }
            if let w = usage?.sevenDay { pill("7d", w.usedPercentage) }
        }
    }
    private func pill(_ label: String, _ value: Double) -> some View {
        HStack(spacing: 3) {
            Text(label).foregroundStyle(.gray)
            Text("\(Int(value))%").foregroundStyle(UsageColor.color(value))
        }
        .font(.system(size: 11, weight: .semibold, design: .rounded))
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(Color.white.opacity(0.1)))
    }
}

private struct UsageBar: View {
    let title: String
    let window: ClaudeUsage.Window?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.caption.weight(.semibold))
                Spacer()
                if let w = window {
                    Text("\(Int(w.usedPercentage))%").font(.caption.weight(.bold)).foregroundStyle(UsageColor.color(w.usedPercentage))
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(UsageColor.color(window?.usedPercentage ?? 0))
                        .frame(width: g.size.width * CGFloat(min(100, window?.usedPercentage ?? 0) / 100))
                }
            }
            .frame(height: 6)
            if let r = window?.resetsAt {
                Text("Làm mới \(Date(timeIntervalSince1970: r), format: .relative(presentation: .named))")
                    .font(.caption2).foregroundStyle(.gray)
            }
        }
    }
}

enum UsageColor {
    static func color(_ v: Double) -> Color { v >= 85 ? .red : v >= 60 ? .orange : .green }
}

private struct NotchButton: View {
    let title: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(Capsule().fill(color))
        }
        .buttonStyle(.plain)
    }
}

/// Linh vật pixel của Claude Code. Khi đang làm việc thì nhún nhảy, chân bước và chớp mắt.
struct ClaudeSpark: View {
    let animating: Bool

    var body: some View {
        if animating {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let step = Int(t * 4) % 2                          // chân bước 4 nhịp/giây
                let blink = t.truncatingRemainder(dividingBy: 3.2) < 0.14 // chớp mắt mỗi ~3s
                ClaudeMascot(legStep: step, eyesClosed: blink)
                    .offset(y: step == 0 ? 0 : -1)
            }
        } else {
            ClaudeMascot(legStep: 0, eyesClosed: false)
        }
    }
}

struct ClaudeMascot: View {
    var legStep = 0
    var eyesClosed = false
    static let color = Color(red: 0.85, green: 0.47, blue: 0.34)

    var body: some View {
        ClaudeMascotShape(legStep: legStep, eyesClosed: eyesClosed)
            .fill(Self.color, style: FillStyle(eoFill: true))
            .aspectRatio(16.0 / 11.0, contentMode: .fit)
    }
}

/// Lưới 16 x 11 ô: thân 12x9, hai tay ngang, 4 chân, 2 mắt khoét rỗng.
struct ClaudeMascotShape: Shape {
    var legStep = 0
    var eyesClosed = false

    func path(in r: CGRect) -> Path {
        let u = min(r.width / 16, r.height / 11)
        let ox = r.midX - 8 * u, oy = r.midY - 5.5 * u
        func cell(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
            CGRect(x: ox + x * u, y: oy + y * u, width: w * u, height: h * u)
        }
        var p = Path()
        p.addRect(cell(2, 0, 12, 9))     // thân
        p.addRect(cell(0, 4.2, 2, 2.1))  // tay trái
        p.addRect(cell(14, 4.2, 2, 2.1)) // tay phải
        // chân: hai cặp so le khi bước
        let lift: [Double] = legStep == 0 ? [0, 0.6, 0, 0.6] : [0.6, 0, 0.6, 0]
        for (i, x) in [3.0, 5.0, 10.0, 12.0].enumerated() {
            p.addRect(cell(x, 9, 1, 2 - lift[i]))
        }
        // mắt (khoét rỗng bằng even-odd)
        let eyeH = eyesClosed ? 0.4 : 2.3
        let eyeY = eyesClosed ? 3.2 : 2.1
        p.addRect(cell(4, eyeY, 1, eyeH))
        p.addRect(cell(11, eyeY, 1, eyeH))
        return p
    }
}

private struct Equalizer: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4) { i in
                    Capsule().fill(Color.white)
                        .frame(width: 2.5, height: 3 + 9 * abs(sin(t * (2.2 + Double(i) * 0.7) + Double(i))))
                }
            }
        }
    }
}

/// Xếp các nút xuống dòng khi hết chỗ.
struct FlowRow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, width: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > maxW && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height); width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

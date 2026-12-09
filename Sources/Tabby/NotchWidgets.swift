import SwiftUI

// MARK: - Thành phần vẽ

/// Vòng tròn đo phần trăm, gradient xanh → vàng → đỏ theo mức tải.
struct RingGauge: View {
    let value: Double          // 0…1
    let label: String
    let detail: String
    var size: CGFloat = 64

    private var color: Color { value >= 0.85 ? .red : value >= 0.6 ? .orange : .green }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: size * 0.11)
                Circle()
                    .trim(from: 0, to: max(0.005, min(1, value)))
                    .stroke(AngularGradient(colors: [.green, .yellow, .orange, .red, .green],
                                            center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)),
                            style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: color.opacity(0.6), radius: 4)
                VStack(spacing: 0) {
                    Text("\(Int((value * 100).rounded()))")
                        .font(.system(size: size * 0.28, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text("%").font(.system(size: size * 0.13, weight: .semibold)).foregroundStyle(.gray)
                }
            }
            .frame(width: size, height: size)
            .animation(.easeInOut(duration: 0.6), value: value)
            Text(label).font(.system(size: 11, weight: .semibold))
            Text(detail).font(.system(size: 9)).foregroundStyle(.gray).lineLimit(1)
        }
    }
}

/// Biểu đồ đường nhỏ có tô gradient bên dưới.
struct Sparkline: View {
    let values: [Double]   // 0…1
    var color: Color = .green

    var body: some View {
        GeometryReader { g in
            let pts = points(in: g.size)
            ZStack {
                if pts.count > 1 {
                    Path { p in
                        p.move(to: CGPoint(x: pts[0].x, y: g.size.height))
                        pts.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: pts.last!.x, y: g.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.45), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    Path { p in
                        p.move(to: pts[0])
                        pts.dropFirst().forEach { p.addLine(to: $0) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    private func points(in s: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let step = s.width / CGFloat(29)
        let start = s.width - step * CGFloat(values.count - 1)
        return values.enumerated().map { i, v in
            CGPoint(x: start + CGFloat(i) * step, y: s.height - CGFloat(min(1, max(0, v))) * (s.height - 2) - 1)
        }
    }
}

// MARK: - Thẻ thời tiết

struct WeatherCard: View {
    @ObservedObject var weather: Weather
    var compact = false

    var body: some View {
        Group {
            if let w = weather.current {
                let g = Weather.gradient(w.code, day: w.isDay)
                HStack(spacing: compact ? 8 : 12) {
                    Image(systemName: Weather.symbol(w.code, day: w.isDay))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: compact ? 26 : 38))
                        .shadow(color: .black.opacity(0.3), radius: 4)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(Int(w.temperature.rounded()))°")
                                .font(.system(size: compact ? 24 : 32, weight: .semibold, design: .rounded))
                            if !compact {
                                Text("C").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                            }
                        }
                        Text(Weather.describe(w.code)).font(.system(size: compact ? 10 : 12, weight: .medium))
                        if !compact {
                            Text("Cao \(Int(w.high.rounded()))° · Thấp \(Int(w.low.rounded()))° · Ẩm \(w.humidity)%")
                                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.75))
                        }
                        if !w.city.isEmpty {
                            Label(w.city, systemImage: "location.fill").font(.system(size: 9)).foregroundStyle(.white.opacity(0.7))
                                .labelStyle(.titleAndIcon).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(
                    LinearGradient(colors: g.map { Color(red: $0.0, green: $0.1, blue: $0.2) },
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.12)))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                )
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "cloud.sun").font(.title2).foregroundStyle(.gray)
                    Text(weather.error ?? "Đang lấy thời tiết…").font(.caption).foregroundStyle(.gray)
                }
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
            }
        }
    }
}

// MARK: - Thẻ hệ thống

struct SystemCard: View {
    @ObservedObject var stats: SystemStats
    @ObservedObject var settings = Settings.shared
    var ringSize: CGFloat = 64
    var showSparkline = true

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if settings.showCPU {
                VStack(spacing: 6) {
                    RingGauge(value: stats.cpu, label: "CPU", detail: "\(ProcessInfo.processInfo.activeProcessorCount) nhân", size: ringSize)
                    if showSparkline {
                        Sparkline(values: stats.cpuHistory, color: stats.cpu >= 0.85 ? .red : stats.cpu >= 0.6 ? .orange : .green)
                            .frame(width: ringSize + 16, height: 18)
                    }
                }
            }
            if settings.showRAM {
                RingGauge(value: stats.memFraction, label: "RAM",
                          detail: "\(SystemStats.formatBytes(stats.memUsed)) / \(SystemStats.formatBytes(stats.memTotal))", size: ringSize)
            }
            if settings.showCPU || settings.showRAM, let b = stats.battery {
                VStack(spacing: 4) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.5), lineWidth: 2)
                            .frame(width: ringSize * 0.62, height: ringSize * 0.34)
                        HStack {
                            RoundedRectangle(cornerRadius: 4).fill(BatteryColor.color(b.percent))
                                .frame(width: max(3, (ringSize * 0.62 - 6) * CGFloat(b.percent) / 100), height: ringSize * 0.34 - 6)
                            Spacer(minLength: 0)
                        }
                        .frame(width: ringSize * 0.62 - 6)
                        if b.charging { Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(.white) }
                    }
                    .frame(width: ringSize, height: ringSize)
                    Text("Pin").font(.system(size: 11, weight: .semibold))
                    Text("\(b.percent)%\(b.charging ? " · sạc" : "")").font(.system(size: 9)).foregroundStyle(.gray)
                }
            }
        }
    }
}

/// Tab 📊 Hệ thống: CPU, RAM, pin Mac — vòng đo lớn.
struct SystemPage: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var stats = SystemStats.shared

    var body: some View {
        Group {
            if settings.showCPU || settings.showRAM {
                HStack(alignment: .center, spacing: 28) {
                    SystemCard(stats: stats, ringSize: 84, showSparkline: false)
                    if settings.showCPU {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("CPU · 1 phút").font(.caption.weight(.semibold)).foregroundStyle(.gray)
                                Spacer()
                                Text("đỉnh \(Int(((stats.cpuHistory.max() ?? 0) * 100).rounded()))%")
                                    .font(.system(size: 10, design: .rounded)).foregroundStyle(.gray)
                            }
                            Sparkline(values: stats.cpuHistory,
                                      color: stats.cpu >= 0.85 ? .red : stats.cpu >= 0.6 ? .orange : .green)
                                .frame(height: 70)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
                        }
                        .frame(width: 190)
                    }
                }
            } else {
                Text("Bật CPU / RAM trong Cài đặt → Tiện ích trên tai thỏ").font(.caption).foregroundStyle(.gray)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Tab ⛅ Thời tiết: hiện tại + 6 giờ tới + 3 ngày tới.
struct WeatherPage: View {
    @ObservedObject var weather: Weather
    @ObservedObject var settings = Settings.shared

    private static let hourFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH'h'"; return f }()
    private static let weekdays = ["CN", "T2", "T3", "T4", "T5", "T6", "T7"]

    var body: some View {
        Group {
            if !settings.showWeather {
                Text("Bật Thời tiết trong Cài đặt → Tiện ích trên tai thỏ").font(.caption).foregroundStyle(.gray)
            } else {
                HStack(alignment: .top, spacing: 16) {
                    WeatherCard(weather: weather).frame(width: 230)
                    if let w = weather.current {
                        VStack(alignment: .leading, spacing: 10) {
                            // Theo giờ
                            HStack(spacing: 0) {
                                ForEach(w.hourly.prefix(6)) { h in
                                    VStack(spacing: 4) {
                                        Text(Self.hourFmt.string(from: h.time)).font(.system(size: 10)).foregroundStyle(.gray)
                                        Image(systemName: Weather.symbol(h.code, day: h.isDay))
                                            .symbolRenderingMode(.multicolor).font(.system(size: 15)).frame(height: 18)
                                        Text("\(Int(h.temperature.rounded()))°").font(.system(size: 12, weight: .semibold, design: .rounded))
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
                            // 3 ngày tới
                            VStack(spacing: 5) {
                                ForEach(w.daily.prefix(3)) { d in
                                    HStack(spacing: 8) {
                                        Text(Self.weekdays[(Calendar.current.component(.weekday, from: d.date) - 1) % 7])
                                            .font(.system(size: 11, weight: .semibold)).frame(width: 24, alignment: .leading)
                                        Image(systemName: Weather.symbol(d.code, day: true))
                                            .symbolRenderingMode(.multicolor).font(.system(size: 13)).frame(width: 22)
                                        if d.rainChance >= 30 {
                                            Text("\(d.rainChance)%").font(.system(size: 9, weight: .semibold)).foregroundStyle(.cyan)
                                                .frame(width: 28, alignment: .leading)
                                        } else {
                                            Spacer().frame(width: 28)
                                        }
                                        Text("\(Int(d.low.rounded()))°").font(.system(size: 11, design: .rounded)).foregroundStyle(.gray)
                                            .frame(width: 26, alignment: .trailing)
                                        TempRangeBar(low: d.low, high: d.high, weekLow: w.daily.map(\.low).min() ?? d.low,
                                                     weekHigh: w.daily.map(\.high).max() ?? d.high)
                                            .frame(height: 5)
                                        Text("\(Int(d.high.rounded()))°").font(.system(size: 11, weight: .semibold, design: .rounded))
                                            .frame(width: 26, alignment: .leading)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Thanh nhiệt độ thấp → cao kiểu app Thời tiết của iPhone.
private struct TempRangeBar: View {
    let low: Double, high: Double, weekLow: Double, weekHigh: Double
    var body: some View {
        GeometryReader { g in
            let span = max(1, weekHigh - weekLow)
            let x0 = g.size.width * CGFloat((low - weekLow) / span)
            let x1 = g.size.width * CGFloat((high - weekLow) / span)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule()
                    .fill(LinearGradient(colors: [.cyan, .green, .yellow, .orange], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, x1 - x0))
                    .offset(x: x0)
            }
        }
    }
}

/// Trang chủ khi không phát nhạc: thời tiết + CPU/RAM gọn.
struct HomeWidgets: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        VStack(spacing: 10) {
            if settings.showWeather { WeatherCard(weather: .shared, compact: true) }
            if settings.showCPU || settings.showRAM {
                SystemCard(stats: .shared, ringSize: 46, showSparkline: false)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

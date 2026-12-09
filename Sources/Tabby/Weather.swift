import Foundation
import Combine

/// Thời tiết từ Open-Meteo (miễn phí, không cần API key). Vị trí: thành phố người dùng nhập, hoặc đoán theo IP.
final class Weather: ObservableObject {
    static let shared = Weather()

    struct Current: Equatable {
        var city: String
        var temperature: Double
        var feelsLike: Double
        var humidity: Int
        var code: Int
        var isDay: Bool
        var high: Double
        var low: Double
        var updated: Date
        var hourly: [Hour] = []
        var daily: [Day] = []
    }

    struct Hour: Equatable, Identifiable {
        var id: Date { time }
        let time: Date
        let temperature: Double
        let code: Int
        let isDay: Bool
    }

    struct Day: Equatable, Identifiable {
        var id: Date { date }
        let date: Date
        let code: Int
        let high: Double
        let low: Double
        let rainChance: Int
    }

    @Published private(set) var current: Current?
    @Published private(set) var error: String?

    private var timer: Timer?
    private var location: (lat: Double, lon: Double, city: String, query: String)?

    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func stop() { timer?.invalidate(); timer = nil }

    /// Gọi lại khi người dùng đổi thành phố
    func refresh() {
        let query = Settings.shared.weatherCity.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                let loc = try await resolveLocation(query)
                let c = try await fetch(lat: loc.lat, lon: loc.lon, city: loc.city)
                await MainActor.run { self.current = c; self.error = nil }
            } catch {
                Log.write("thời tiết: lỗi \(error.localizedDescription)")
                await MainActor.run { self.error = "Không lấy được thời tiết" }
            }
        }
    }

    private func resolveLocation(_ query: String) async throws -> (lat: Double, lon: Double, city: String) {
        if let l = location, l.query == query { return (l.lat, l.lon, l.city) }
        let result: (Double, Double, String)
        if query.isEmpty {
            // Đoán vị trí theo IP (mức thành phố)
            let json = try await getJSON("https://ipwho.is/?fields=latitude,longitude,city,success")
            guard let lat = json["latitude"] as? Double, let lon = json["longitude"] as? Double else { throw URLError(.cannotParseResponse) }
            result = (lat, lon, json["city"] as? String ?? "")
        } else {
            let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            let json = try await getJSON("https://geocoding-api.open-meteo.com/v1/search?name=\(q)&count=1&language=vi")
            guard let first = (json["results"] as? [[String: Any]])?.first,
                  let lat = first["latitude"] as? Double, let lon = first["longitude"] as? Double else { throw URLError(.fileDoesNotExist) }
            result = (lat, lon, first["name"] as? String ?? query)
        }
        location = (result.0, result.1, result.2, query)
        return result
    }

    private func fetch(lat: Double, lon: Double, city: String) async throws -> Current {
        let url = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)"
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day"
            + "&hourly=temperature_2m,weather_code,is_day&forecast_hours=7"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=4"
        let json = try await getJSON(url)
        guard let cur = json["current"] as? [String: Any], let daily = json["daily"] as? [String: Any] else { throw URLError(.cannotParseResponse) }
        func num(_ any: Any?) -> Double { (any as? Double) ?? Double(any as? Int ?? 0) }
        // Giờ trong JSON là giờ địa phương của vị trí ("2026-12-09T17:00")
        let tz = TimeZone(identifier: json["timezone"] as? String ?? "") ?? .current
        let hf = DateFormatter(); hf.dateFormat = "yyyy-MM-dd'T'HH:mm"; hf.timeZone = tz
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd"; df.timeZone = tz

        var hours: [Hour] = []
        if let h = json["hourly"] as? [String: Any], let times = h["time"] as? [String] {
            let temps = h["temperature_2m"] as? [Any] ?? [], codes = h["weather_code"] as? [Any] ?? [], days = h["is_day"] as? [Any] ?? []
            for (i, t) in times.enumerated().dropFirst() { // bỏ giờ hiện tại
                guard let date = hf.date(from: t), i < temps.count, i < codes.count else { continue }
                hours.append(Hour(time: date, temperature: num(temps[i]), code: Int(num(codes[i])),
                                  isDay: i < days.count ? num(days[i]) == 1 : true))
            }
        }
        var days: [Day] = []
        if let times = daily["time"] as? [String] {
            let codes = daily["weather_code"] as? [Any] ?? [], hi = daily["temperature_2m_max"] as? [Any] ?? []
            let lo = daily["temperature_2m_min"] as? [Any] ?? [], rain = daily["precipitation_probability_max"] as? [Any] ?? []
            for (i, t) in times.enumerated().dropFirst() { // bỏ hôm nay
                guard let date = df.date(from: t), i < codes.count, i < hi.count, i < lo.count else { continue }
                days.append(Day(date: date, code: Int(num(codes[i])), high: num(hi[i]), low: num(lo[i]),
                                rainChance: i < rain.count ? Int(num(rain[i])) : 0))
            }
        }
        return Current(city: city,
                       temperature: num(cur["temperature_2m"]),
                       feelsLike: num(cur["apparent_temperature"]),
                       humidity: Int(num(cur["relative_humidity_2m"])),
                       code: Int(num(cur["weather_code"])),
                       isDay: num(cur["is_day"]) == 1,
                       high: num((daily["temperature_2m_max"] as? [Any])?.first),
                       low: num((daily["temperature_2m_min"] as? [Any])?.first),
                       updated: Date(),
                       hourly: hours,
                       daily: days)
    }

    private func getJSON(_ url: String) async throws -> [String: Any] {
        guard let u = URL(string: url) else { throw URLError(.badURL) }
        var req = URLRequest(url: u)
        req.timeoutInterval = 15
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.cannotParseResponse) }
        return obj
    }

    // MARK: - Mã thời tiết WMO → icon + mô tả

    static func symbol(_ code: Int, day: Bool) -> String {
        switch code {
        case 0: return day ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61, 63, 66, 80, 81: return day ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 65, 67, 82: return "cloud.heavyrain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func describe(_ code: Int) -> String {
        switch code {
        case 0: return "Trời quang"
        case 1: return "Ít mây"
        case 2: return "Có mây"
        case 3: return "Nhiều mây"
        case 45, 48: return "Sương mù"
        case 51...57: return "Mưa phùn"
        case 61, 80: return "Mưa nhẹ"
        case 63, 81: return "Mưa vừa"
        case 65, 82: return "Mưa to"
        case 66, 67: return "Mưa lạnh"
        case 71...77, 85, 86: return "Có tuyết"
        case 95: return "Dông"
        case 96...99: return "Dông, mưa đá"
        default: return "—"
        }
    }

    /// Nền gradient theo trời: ngày nắng xanh, đêm xanh thẫm, mưa / dông xám
    static func gradient(_ code: Int, day: Bool) -> [(Double, Double, Double)] {
        if (51...99).contains(code) { return [(0.27, 0.32, 0.42), (0.13, 0.16, 0.22)] }
        if !day { return [(0.10, 0.14, 0.32), (0.03, 0.05, 0.14)] }
        if code >= 3 { return [(0.42, 0.55, 0.70), (0.24, 0.33, 0.46)] }
        return [(0.25, 0.60, 0.95), (0.10, 0.35, 0.75)]
    }
}

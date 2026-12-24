import Foundation
import Observation

/// The forecast, from Open-Meteo. It is sent a town's name and position, nothing else.
@Observable final class Weather {
    static let shared = Weather()
    struct Hour: Identifiable { let id: Int, label: String, temperature: Int, code: Int, isDay: Bool }
    struct Report { var city: String, temperature: Int, high: Int, low: Int, code: Int, isDay: Bool, hours: [Hour], sunrise: Date, sunset: Date }

    private(set) var report: Report?
    private(set) var failed = false
    @ObservationIgnored private var fetched = Date.distantPast
    @ObservationIgnored private var fetching: Task<Void, Never>?

    /// Until a town is typed in, the one in the Mac's time zone stands in for it.
    var place: String {
        let own = Prefs.shared.city.trimmingCharacters(in: .whitespaces)
        if !own.isEmpty { return own }
        return TimeZone.current.identifier.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? "London"
    }

    func refresh(force: Bool = false) {
        guard !Demo.isOn, force || Date.now.timeIntervalSince(fetched) > 1800 else { return }
        fetched = .now
        fetching?.cancel()
        let name = place
        fetching = Task {
            do {
                let r = try await Self.fetch(name)
                guard !Task.isCancelled else { return }
                report = r; failed = false
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                fetched = .now.addingTimeInterval(-1500) // Try again in five minutes.
            }
        }
    }

    private static func fetch(_ name: String) async throws -> Report {
        struct Places: Decodable { struct P: Decodable { var name: String, latitude: Double, longitude: Double }; var results: [P]? }
        struct Forecast: Decodable {
            struct Now: Decodable { var temperature_2m: Double, weather_code: Int, is_day: Int }
            struct Hours: Decodable { var time: [Double], temperature_2m: [Double], weather_code: [Int], is_day: [Int] }
            struct Days: Decodable { var temperature_2m_max: [Double], temperature_2m_min: [Double], sunrise: [Double], sunset: [Double] }
            var current: Now, hourly: Hours, daily: Days, utc_offset_seconds: Int
        }
        var g = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        g.queryItems = [.init(name: "name", value: name), .init(name: "count", value: "1")]
        let places = try JSONDecoder().decode(Places.self, from: try await URLSession.shared.data(from: g.url!).0)
        guard let p = places.results?.first else { throw URLError(.cannotFindHost) }

        let fahrenheit = Locale.current.measurementSystem == .us
        var f = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        f.queryItems = [
            .init(name: "latitude", value: String(p.latitude)), .init(name: "longitude", value: String(p.longitude)),
            .init(name: "current", value: "temperature_2m,weather_code,is_day"), .init(name: "hourly", value: "temperature_2m,weather_code,is_day"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min,sunrise,sunset"), .init(name: "timezone", value: "auto"),
            .init(name: "forecast_days", value: "2"), .init(name: "timeformat", value: "unixtime"),
            .init(name: "temperature_unit", value: fahrenheit ? "fahrenheit" : "celsius"),
        ]
        let w = try JSONDecoder().decode(Forecast.self, from: try await URLSession.shared.data(from: f.url!).0)
        let now = Date.now.timeIntervalSince1970
        var clock = Date.FormatStyle(date: .omitted, time: .omitted).hour()
        clock.timeZone = TimeZone(secondsFromGMT: w.utc_offset_seconds) ?? .current
        let hours = zip(w.hourly.time.indices, w.hourly.time).filter { $0.1 > now }.prefix(5).map { i, t in
            Hour(id: i, label: Date(timeIntervalSince1970: t).formatted(clock), temperature: Int(w.hourly.temperature_2m[i].rounded()),
                 code: w.hourly.weather_code[i], isDay: w.hourly.is_day[i] == 1)
        }
        guard let hi = w.daily.temperature_2m_max.first, let lo = w.daily.temperature_2m_min.first,
              let up = w.daily.sunrise.first, let down = w.daily.sunset.first else { throw URLError(.badServerResponse) }
        return Report(city: p.name, temperature: Int(w.current.temperature_2m.rounded()), high: Int(hi.rounded()), low: Int(lo.rounded()),
                      code: w.current.weather_code, isDay: w.current.is_day == 1, hours: Array(hours),
                      sunrise: Date(timeIntervalSince1970: up), sunset: Date(timeIntervalSince1970: down))
    }

    static func symbol(_ code: Int, day: Bool) -> String {
        switch code {
        case 0, 1: day ? "sun.max.fill" : "moon.stars.fill"
        case 2: day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }
    static func words(_ code: Int) -> String {
        switch code {
        case 0: "Clear"
        case 1: "Mostly clear"
        case 2: "Partly cloudy"
        case 3: "Cloudy"
        case 45, 48: "Fog"
        case 51...57: "Drizzle"
        case 61...67: "Rain"
        case 80...82: "Showers"
        case 71...77, 85, 86: "Snow"
        case 95...99: "Thunderstorm"
        default: "Cloudy"
        }
    }

    func demo() {
        let start = Calendar.current.startOfDay(for: .now)
        report = Report(city: "Paris", temperature: 18, high: 21, low: 12, code: 2, isDay: true,
                        hours: [("1 PM", 19, 1), ("2 PM", 20, 1), ("3 PM", 21, 2), ("4 PM", 20, 3), ("5 PM", 18, 61)].enumerated().map {
                            Hour(id: $0.offset, label: $0.element.0, temperature: $0.element.1, code: $0.element.2, isDay: true) },
                        sunrise: start.addingTimeInterval(6.6 * 3600), sunset: start.addingTimeInterval(19.8 * 3600))
    }
}

import Foundation

struct ClockFace {
    let date, weekday: String
    let times, offsets: [String]

    init(_ instant: Date) {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var days = [Date]()
        var hours = [String]()
        for zone in ["Asia/Taipei", "America/Chicago", "America/New_York"] {
            let local = TimeZone(identifier: zone)!
            format.timeZone = local
            format.dateFormat = "HH:mm"
            hours.append(format.string(from: instant))
            // Interpret the three civil dates in one common calendar.
            let parts = calendar.dateComponents(in: local, from: instant)
            days.append(calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day))!)
        }
        times = hours
        offsets = days.map {
            let d = calendar.dateComponents([.day], from: days[0], to: $0).day!
            return d == 0 ? "" : (d < 0 ? "−" : "+") + "\(abs(d))d"
        }
        format.timeZone = calendar.timeZone
        format.dateFormat = "yyyy/MM/dd"
        date = format.string(from: days[0])
        format.dateFormat = "EEEE"
        weekday = format.string(from: days[0])
    }
}

func artwork(_ code: Int?) -> String? {
    switch code {
    case 0: return "clear"
    case 1: return "mostly_clear"
    case 2: return "partly_cloudy"
    case 3: return "cloudy"
    case 45: return "fog"
    case 48: return "rime_fog"
    case 51,53,55,56,57: return "drizzle"
    case 61,66: return "light_rain"
    case 63: return "rain"
    case 65,67,96,97,99: return "heavy_rain"
    case 71,73,75,77,85,86: return "snow"
    case 80,81,82,95: return "rain_showers"
    default: return nil
    }
}

struct Weather: Decodable {
    let temperature_2m: Double
    let relative_humidity_2m: Int
    let weather_code: Int?
    var temperature: String { String(format: "%.1f°C", locale: Locale(identifier: "en_US_POSIX"), temperature_2m) }
    var humidity: String { "\(relative_humidity_2m)%" }

    static func decode(_ data: Data) -> Weather? {
        struct Forecast: Decodable { let current: Weather }
        guard let value = try? JSONDecoder().decode(Forecast.self, from: data).current,
              (0...100).contains(value.relative_humidity_2m) else { return nil }
        return value
    }
}

let midnight = Date(timeIntervalSince1970: 1767196800)
let sample = Weather(temperature_2m: 23.4, relative_humidity_2m: 68, weather_code: 2)

func checkLogic() {
    let face = ClockFace(midnight)
    precondition(face.date == "2026/01/01" && face.weekday == "Thursday")
    precondition(face.times == ["00:00","10:00","11:00"] && face.offsets == ["","−1d","−1d"])
    for (utc, aus, hop) in [
        ("03-08T06:59","00:59","01:59"), ("03-08T07:00","01:00","03:00"),
        ("03-08T08:00","03:00","04:00"), ("11-01T05:59","00:59","01:59"),
        ("11-01T06:00","01:00","01:00"), ("11-01T07:00","01:00","02:00")
    ] {
        let now = ISO8601DateFormatter().date(from: "2026-\(utc):00Z")!
        let local = ClockFace(now)
        precondition(Array(local.times.dropFirst()) == [aus,hop] && local.offsets == ["","",""])
    }
    let mixed = ClockFace(midnight.addingTimeInterval(13*3600))
    precondition(mixed.offsets == ["","−1d",""])
    let unknown = Weather.decode(Data(#"{"current":{"temperature_2m":0,"relative_humidity_2m":0,"weather_code":999}}"#.utf8))
    precondition(unknown?.temperature == "0.0°C" && unknown?.humidity == "0%" && artwork(unknown?.weather_code) == nil)
    precondition(Weather.decode(Data("{}".utf8)) == nil && artwork(nil) == nil)
    precondition(artwork(95) == "rain_showers" && artwork(97) == "heavy_rain")
    print("Clock, DST, calendar offsets and weather checks passed")
}

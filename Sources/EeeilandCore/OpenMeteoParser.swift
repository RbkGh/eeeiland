import Foundation

public struct GeoCoordinate: Equatable, Sendable, Codable {
    public var latitude: Double
    public var longitude: Double
    public init(latitude: Double, longitude: Double) { self.latitude = latitude; self.longitude = longitude }
}

/// A place resolved by Open-Meteo geocoding.
public struct GeoPlace: Equatable, Sendable, Codable {
    public var name: String
    public var coordinate: GeoCoordinate
    public var country: String?
    public init(name: String, coordinate: GeoCoordinate, country: String? = nil) {
        self.name = name; self.coordinate = coordinate; self.country = country
    }
}

public enum OpenMeteoError: Error, Equatable {
    case api(reason: String)
    case malformed
}

/// Request URLs and response decoding for the Open-Meteo forecast and geocoding APIs (no key needed).
public enum OpenMeteoParser {
    public static func forecastURL(for c: GeoCoordinate) -> URL? {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        comps?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", c.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", c.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "daily",
                         value: "temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1"),
        ]
        return comps?.url
    }

    public static func geocodingURL(for name: String) -> URL? {
        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        comps?.queryItems = [
            URLQueryItem(name: "name", value: name.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "format", value: "json"),
        ]
        return comps?.url
    }

    // MARK: Forecast

    private struct ErrorBody: Decodable { let error: Bool?; let reason: String? }

    private struct Forecast: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double?
            let weather_code: Int?
            let is_day: Int?
        }
        struct Daily: Decodable {
            let temperature_2m_max: [Double?]?
            let temperature_2m_min: [Double?]?
            let sunrise: [String?]?
            let sunset: [String?]?
            let precipitation_probability_max: [Int?]?
        }
        let utc_offset_seconds: Int?
        let current: Current?
        let daily: Daily?
    }

    public static func parseForecast(_ data: Data, locationName: String?, fetchedAt: Date) throws -> WeatherSnapshot {
        try throwIfError(data)
        let f: Forecast
        do { f = try JSONDecoder().decode(Forecast.self, from: data) } catch { throw OpenMeteoError.malformed }
        guard let current = f.current, let temperature = current.temperature_2m, let code = current.weather_code
        else { throw OpenMeteoError.malformed }
        let offset = TimeZone(secondsFromGMT: f.utc_offset_seconds ?? 0) ?? TimeZone(secondsFromGMT: 0)
        func date(_ s: String??) -> Date? {
            guard let s = s ?? nil else { return nil }
            return localDate(s, timeZone: offset)
        }
        let daily = f.daily
        return WeatherSnapshot(
            temperature: temperature, code: code, isDay: (current.is_day ?? 1) != 0,
            high: (daily?.temperature_2m_max?.first ?? nil) ?? temperature,
            low: (daily?.temperature_2m_min?.first ?? nil) ?? temperature,
            sunrise: date(daily?.sunrise?.first), sunset: date(daily?.sunset?.first),
            precipitationProbability: daily?.precipitation_probability_max?.first ?? nil,
            locationName: locationName, fetchedAt: fetchedAt)
    }

    /// Open-Meteo returns local times ("2026-12-15T08:12") when `timezone=auto`.
    static func localDate(_ s: String, timeZone: TimeZone?) -> Date? {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = timeZone
        for pattern in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss"] {
            fmt.dateFormat = pattern
            if let d = fmt.date(from: s) { return d }
        }
        return nil
    }

    // MARK: Geocoding

    private struct Geocoding: Decodable {
        struct Result: Decodable {
            let name: String
            let latitude: Double
            let longitude: Double
            let country: String?
        }
        let results: [Result]?
    }

    /// The first result, or nil when the name matched nothing.
    public static func parseGeocoding(_ data: Data) throws -> GeoPlace? {
        try throwIfError(data)
        let g: Geocoding
        do { g = try JSONDecoder().decode(Geocoding.self, from: data) } catch { throw OpenMeteoError.malformed }
        guard let r = g.results?.first else { return nil }
        return GeoPlace(name: r.name, coordinate: GeoCoordinate(latitude: r.latitude, longitude: r.longitude),
                        country: r.country)
    }

    private static func throwIfError(_ data: Data) throws {
        if let body = try? JSONDecoder().decode(ErrorBody.self, from: data), body.error == true {
            throw OpenMeteoError.api(reason: body.reason ?? "unknown error")
        }
    }
}

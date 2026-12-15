import Foundation

/// WMO weather interpretation codes (as used by Open-Meteo) → SF Symbols and short text.
public enum WeatherCode {
    public static func symbol(for code: Int, isDay: Bool) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1: isDay ? "sun.max.fill" : "moon.fill"
        case 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51, 53, 55: "cloud.drizzle.fill"
        case 56, 57, 66, 67: "cloud.sleet.fill"
        case 61, 63: "cloud.rain.fill"
        case 65, 82: "cloud.heavyrain.fill"
        case 71, 73, 75, 77, 85, 86: "cloud.snow.fill"
        case 80, 81: isDay ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 95, 96, 99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }

    public static func description(for code: Int) -> String {
        switch code {
        case 0: "Clear"
        case 1: "Mostly Clear"
        case 2: "Partly Cloudy"
        case 3: "Cloudy"
        case 45, 48: "Fog"
        case 51, 53, 55: "Drizzle"
        case 56, 57: "Freezing Drizzle"
        case 61, 63: "Rain"
        case 65: "Heavy Rain"
        case 66, 67: "Freezing Rain"
        case 71, 73, 75: "Snow"
        case 77: "Snow Grains"
        case 80, 81: "Showers"
        case 82: "Heavy Showers"
        case 85, 86: "Snow Showers"
        case 95: "Thunderstorm"
        case 96, 99: "Thunderstorm with Hail"
        default: "Unknown"
        }
    }
}

public enum TemperatureFormat {
    /// `.auto` resolves to °F for locales using the US measurement system, else °C.
    public static func resolved(_ unit: TemperatureUnit, locale: Locale = .current) -> TemperatureUnit {
        guard unit == .auto else { return unit }
        return locale.measurementSystem == .us ? .fahrenheit : .celsius
    }

    /// Converts from °C to the resolved unit.
    public static func value(_ celsius: Double, unit: TemperatureUnit, locale: Locale = .current) -> Double {
        resolved(unit, locale: locale) == .fahrenheit ? celsius * 9 / 5 + 32 : celsius
    }

    /// Rounded degrees without the unit letter, as Apple's weather glyphs show it: "21°", "-3°".
    public static func string(_ celsius: Double, unit: TemperatureUnit, locale: Locale = .current) -> String {
        let v = value(celsius, unit: unit, locale: locale)
        guard v.isFinite else { return "--°" }
        let rounded = Int(v.rounded())
        return "\(rounded)°"
    }
}

extension WeatherSnapshot {
    /// Whether the snapshot is younger than `maxAge` at `now`.
    public func isFresh(at now: Date, maxAge: TimeInterval) -> Bool {
        let age = now.timeIntervalSince(fetchedAt)
        return age >= 0 && age < maxAge
    }
}

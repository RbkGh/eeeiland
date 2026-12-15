import Testing
import Foundation
@testable import EeeilandCore

struct WeatherCodeTests {
    @Test func symbols() {
        #expect(WeatherCode.symbol(for: 0, isDay: true) == "sun.max.fill")
        #expect(WeatherCode.symbol(for: 0, isDay: false) == "moon.stars.fill")
        #expect(WeatherCode.symbol(for: 2, isDay: false) == "cloud.moon.fill")
        #expect(WeatherCode.symbol(for: 63, isDay: true) == "cloud.rain.fill")
        #expect(WeatherCode.symbol(for: 75, isDay: true) == "cloud.snow.fill")
        #expect(WeatherCode.symbol(for: 95, isDay: false) == "cloud.bolt.rain.fill")
        #expect(WeatherCode.symbol(for: 1234, isDay: true) == "cloud.fill")
    }

    @Test func descriptions() {
        #expect(WeatherCode.description(for: 3) == "Cloudy")
        #expect(WeatherCode.description(for: 45) == "Fog")
        #expect(WeatherCode.description(for: 99) == "Thunderstorm with Hail")
    }

    @Test func temperature() {
        let us = Locale(identifier: "en_US"), de = Locale(identifier: "de_DE")
        #expect(TemperatureFormat.resolved(.auto, locale: us) == .fahrenheit)
        #expect(TemperatureFormat.resolved(.auto, locale: de) == .celsius)
        #expect(TemperatureFormat.string(20, unit: .auto, locale: us) == "68°")
        #expect(TemperatureFormat.string(20.6, unit: .auto, locale: de) == "21°")
        #expect(TemperatureFormat.string(-0.4, unit: .celsius) == "0°")
        #expect(TemperatureFormat.string(-3.6, unit: .celsius) == "-4°")
        #expect(TemperatureFormat.string(0, unit: .fahrenheit, locale: de) == "32°")
    }

    @Test func freshness() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        let s = WeatherSnapshot(temperature: 1, code: 0, isDay: true, high: 2, low: 0, fetchedAt: t)
        #expect(s.isFresh(at: t.addingTimeInterval(3 * 3600 - 1), maxAge: 3 * 3600))
        #expect(!s.isFresh(at: t.addingTimeInterval(3 * 3600), maxAge: 3 * 3600))
    }
}

struct OpenMeteoParserTests {
    let forecast = """
    {"latitude":52.52,"longitude":13.419998,"generationtime_ms":0.05,"utc_offset_seconds":3600,
     "timezone":"Europe/Berlin","timezone_abbreviation":"GMT+1","elevation":38.0,
     "current_units":{"time":"iso8601","interval":"seconds","temperature_2m":"°C","weather_code":"wmo code","is_day":""},
     "current":{"time":"2026-12-15T10:15","interval":900,"temperature_2m":3.4,"weather_code":61,"is_day":1},
     "daily_units":{"time":"iso8601","temperature_2m_max":"°C"},
     "daily":{"time":["2026-12-15"],"temperature_2m_max":[4.8],"temperature_2m_min":[0.9],
              "sunrise":["2026-12-15T08:12"],"sunset":["2026-12-15T15:53"],"precipitation_probability_max":[35]}}
    """

    @Test func parsesForecast() throws {
        let fetched = Date(timeIntervalSince1970: 5)
        let s = try OpenMeteoParser.parseForecast(Data(forecast.utf8), locationName: "Berlin", fetchedAt: fetched)
        #expect(s.temperature == 3.4)
        #expect(s.code == 61)
        #expect(s.isDay)
        #expect(s.high == 4.8 && s.low == 0.9)
        #expect(s.precipitationProbability == 35)
        #expect(s.locationName == "Berlin")
        #expect(s.fetchedAt == fetched)
        // 08:12 at UTC+1 = 07:12 UTC
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let sunrise = try #require(s.sunrise)
        #expect(cal.dateComponents([.hour, .minute], from: sunrise) == DateComponents(hour: 7, minute: 12))
        #expect(s.sunset != nil)
    }

    @Test func nullDailyFallsBackToCurrent() throws {
        let json = """
        {"utc_offset_seconds":0,"current":{"temperature_2m":10.0,"weather_code":0,"is_day":0},
         "daily":{"temperature_2m_max":[null],"temperature_2m_min":[null],"sunrise":[null],"sunset":[null],
                  "precipitation_probability_max":[null]}}
        """
        let s = try OpenMeteoParser.parseForecast(Data(json.utf8), locationName: nil, fetchedAt: .distantPast)
        #expect(s.high == 10 && s.low == 10)
        #expect(!s.isDay)
        #expect(s.sunrise == nil && s.precipitationProbability == nil)
    }

    @Test func apiError() {
        let json = #"{"error":true,"reason":"Latitude must be in range of -90 to 90°."}"#
        #expect(throws: OpenMeteoError.api(reason: "Latitude must be in range of -90 to 90°.")) {
            try OpenMeteoParser.parseForecast(Data(json.utf8), locationName: nil, fetchedAt: .distantPast)
        }
        #expect(throws: OpenMeteoError.malformed) {
            try OpenMeteoParser.parseForecast(Data("{}".utf8), locationName: nil, fetchedAt: .distantPast)
        }
    }

    @Test func parsesGeocoding() throws {
        let json = """
        {"results":[{"id":2950159,"name":"Berlin","latitude":52.52437,"longitude":13.41053,"elevation":74.0,
                     "feature_code":"PPLC","country_code":"DE","timezone":"Europe/Berlin","country":"Germany",
                     "admin1":"Land Berlin"}],"generationtime_ms":0.6}
        """
        let place = try #require(try OpenMeteoParser.parseGeocoding(Data(json.utf8)))
        #expect(place.name == "Berlin")
        #expect(place.coordinate == GeoCoordinate(latitude: 52.52437, longitude: 13.41053))
        #expect(place.country == "Germany")
        #expect(try OpenMeteoParser.parseGeocoding(Data(#"{"generationtime_ms":0.2}"#.utf8)) == nil)
    }

    @Test func urls() throws {
        let f = try #require(OpenMeteoParser.forecastURL(for: GeoCoordinate(latitude: 52.52, longitude: 13.41)))
        let s = f.absoluteString
        #expect(s.hasPrefix("https://api.open-meteo.com/v1/forecast?"))
        #expect(s.contains("latitude=52.5200") && s.contains("longitude=13.4100"))
        #expect(s.contains("current=temperature_2m,weather_code,is_day"))
        #expect(s.contains("timezone=auto") && s.contains("forecast_days=1"))
        let g = try #require(OpenMeteoParser.geocodingURL(for: " New York "))
        #expect(g.absoluteString == "https://geocoding-api.open-meteo.com/v1/search?name=New%20York&count=1&format=json")
    }
}

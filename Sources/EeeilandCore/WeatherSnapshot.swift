import Foundation

/// Current conditions plus today's range, as fetched from Open-Meteo. Temperatures are °C.
public struct WeatherSnapshot: Equatable, Sendable, Codable {
    public var temperature: Double
    /// WMO weather interpretation code.
    public var code: Int
    public var isDay: Bool
    public var high: Double
    public var low: Double
    public var sunrise: Date?
    public var sunset: Date?
    public var precipitationProbability: Int?
    public var locationName: String?
    public var fetchedAt: Date

    public init(temperature: Double, code: Int, isDay: Bool, high: Double, low: Double, sunrise: Date? = nil,
                sunset: Date? = nil, precipitationProbability: Int? = nil, locationName: String? = nil,
                fetchedAt: Date) {
        self.temperature = temperature; self.code = code; self.isDay = isDay; self.high = high; self.low = low
        self.sunrise = sunrise; self.sunset = sunset; self.precipitationProbability = precipitationProbability
        self.locationName = locationName; self.fetchedAt = fetchedAt
    }
}

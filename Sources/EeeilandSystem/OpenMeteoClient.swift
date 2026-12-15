import Foundation
import EeeilandCore

public protocol WeatherFetching: AnyObject {
    func forecast(at coordinate: GeoCoordinate, locationName: String?) async throws -> WeatherSnapshot
    /// The best match for a city name, or nil.
    func geocode(_ name: String) async throws -> GeoPlace?
}

/// Open-Meteo over URLSession (no API key).
public final class OpenMeteoClient: WeatherFetching {
    private let session: URLSession

    public init(session: URLSession = .shared) { self.session = session }

    public func forecast(at coordinate: GeoCoordinate, locationName: String?) async throws -> WeatherSnapshot {
        guard let url = OpenMeteoParser.forecastURL(for: coordinate) else { throw URLError(.badURL) }
        let data = try await fetch(url)
        return try OpenMeteoParser.parseForecast(data, locationName: locationName, fetchedAt: Date())
    }

    public func geocode(_ name: String) async throws -> GeoPlace? {
        guard let url = OpenMeteoParser.geocodingURL(for: name) else { throw URLError(.badURL) }
        return try OpenMeteoParser.parseGeocoding(try await fetch(url))
    }

    private func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Eeeiland", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        // Open-Meteo reports parameter errors as JSON with status 400; let the parser surface the reason.
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode), http.statusCode != 400 {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

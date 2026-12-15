import Foundation
import MapKit
import EeeilandCore
import os

public protocol TravelTimeEstimating: AnyObject {
    /// Travel time in seconds from `origin` to the place described by `address`; nil when the address
    /// cannot be resolved or no route exists. Completion on the main queue.
    func travelTime(from origin: GeoCoordinate, to address: String, transport: TransportType,
                    _ completion: @escaping (TimeInterval?) -> Void)
}

/// Resolves the address with `MKLocalSearch` (cached) and asks `MKDirections` for an ETA.
public final class TravelTimeEstimator: TravelTimeEstimating {
    private var places: [String: MKMapItem] = [:]
    private let log = Logger(subsystem: "com.eeeiland.app", category: "TravelTimeEstimator")

    public init() {}

    public func travelTime(from origin: GeoCoordinate, to address: String, transport: TransportType,
                           _ completion: @escaping (TimeInterval?) -> Void) {
        resolve(address) { [weak self] destination in
            guard let self, let destination else { completion(nil); return }
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(
                latitude: origin.latitude, longitude: origin.longitude)))
            request.destination = destination
            request.transportType = Self.mkType(transport)
            MKDirections(request: request).calculateETA { response, error in
                if let error {
                    self.log.info("ETA failed: \(error.localizedDescription, privacy: .public)")
                }
                let eta = response?.expectedTravelTime
                DispatchQueue.main.async { completion(eta) }
            }
        }
    }

    static func mkType(_ t: TransportType) -> MKDirectionsTransportType {
        switch t {
        case .drive: return .automobile
        case .walk: return .walking
        case .transit: return .transit
        }
    }

    private func resolve(_ address: String, _ completion: @escaping (MKMapItem?) -> Void) {
        let key = address.lowercased()
        if let cached = places[key] { completion(cached); return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = address
        MKLocalSearch(request: request).start { [weak self] response, error in
            DispatchQueue.main.async {
                if let error {
                    self?.log.info("Address lookup failed: \(error.localizedDescription, privacy: .public)")
                }
                let item = response?.mapItems.first
                if let item { self?.places[key] = item }
                completion(item)
            }
        }
    }
}

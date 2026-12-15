import Foundation
import CoreLocation
import EeeilandCore
import os

public protocol LocationProviding: AnyObject {
    /// Called on the main queue when the authorization changes (also once right after creation).
    var onAuthorizationChange: ((PermissionState) -> Void)? { get set }
    func authorization() -> PermissionState
    /// Prompts for location access when not determined.
    func requestAuthorization()
    /// One-shot current location; nil when not authorized or unavailable. Completion on the main queue.
    func currentLocation(_ completion: @escaping (GeoCoordinate?) -> Void)
    /// The locality ("Berlin") for a coordinate, or nil. Completion on the main queue.
    func placeName(for coordinate: GeoCoordinate, _ completion: @escaping (String?) -> Void)
}

/// CoreLocation one-shot provider. Create and use on the main thread.
public final class LocationProvider: NSObject, LocationProviding, CLLocationManagerDelegate {
    public var onAuthorizationChange: ((PermissionState) -> Void)?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var pending: [(GeoCoordinate?) -> Void] = []
    private var timeout: DispatchWorkItem?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "LocationProvider")

    public override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    public func authorization() -> PermissionState { Self.state(manager.authorizationStatus) }

    static func state(_ status: CLAuthorizationStatus) -> PermissionState {
        switch status {
        case .authorizedAlways, .authorizedWhenInUse: return .granted
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }

    public func requestAuthorization() {
        guard manager.authorizationStatus == .notDetermined else { return }
        manager.requestWhenInUseAuthorization()
    }

    public func currentLocation(_ completion: @escaping (GeoCoordinate?) -> Void) {
        guard authorization() == .granted else { completion(nil); return }
        if let last = manager.location, Date().timeIntervalSince(last.timestamp) < 10 * 60 {
            completion(GeoCoordinate(latitude: last.coordinate.latitude, longitude: last.coordinate.longitude))
            return
        }
        pending.append(completion)
        guard pending.count == 1 else { return }
        manager.requestLocation()
        let item = DispatchWorkItem { [weak self] in
            self?.log.info("Location request timed out")
            self?.finish(nil)
        }
        timeout = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: item)
    }

    public func placeName(for coordinate: GeoCoordinate, _ completion: @escaping (String?) -> Void) {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        geocoder.reverseGeocodeLocation(location) { placemarks, _ in
            let p = placemarks?.first
            let name = p?.locality ?? p?.subAdministrativeArea ?? p?.administrativeArea ?? p?.name
            DispatchQueue.main.async { completion(name) }
        }
    }

    private func finish(_ coordinate: GeoCoordinate?) {
        timeout?.cancel()
        timeout = nil
        let callbacks = pending
        pending = []
        callbacks.forEach { $0(coordinate) }
    }

    // MARK: CLLocationManagerDelegate (delivered on the main thread, where the manager was created)

    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        finish(GeoCoordinate(latitude: c.latitude, longitude: c.longitude))
    }

    public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        log.error("Location failed: \(error.localizedDescription, privacy: .public)")
        finish(nil)
    }

    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let state = authorization()
        DispatchQueue.main.async { [weak self] in self?.onAuthorizationChange?(state) }
    }
}

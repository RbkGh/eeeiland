import AppKit
import Foundation
import Observation
import EeeilandCore
import EeeilandSystem
import os

/// Current weather from Open-Meteo for the current location (or the city typed in settings), refreshed every
/// 30 minutes and on wake. The last snapshot is cached in `UserDefaults` and shown at launch while < 3 h old.
@MainActor
@Observable
final class WeatherManager {
    private(set) var current: WeatherSnapshot?
    private(set) var locationAuthorization: PermissionState = .notDetermined

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let client: WeatherFetching
    @ObservationIgnored private let location: LocationProviding
    @ObservationIgnored private let scheduler: Scheduler
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let log = Logger(subsystem: "com.eeeiland.app", category: "WeatherManager")

    @ObservationIgnored private var started = false
    @ObservationIgnored private var refreshTimer: Cancellable?
    @ObservationIgnored private var cityTimer: Cancellable?
    @ObservationIgnored private var wakeToken: NSObjectProtocol?
    @ObservationIgnored private var inFlight = false
    @ObservationIgnored private var applied: (enabled: Bool, city: String)?
    /// Geocoded city, keyed by the typed name.
    @ObservationIgnored private var cityCache: (name: String, place: GeoPlace)?

    private static let refreshInterval: TimeInterval = 30 * 60
    private static let maxAge: TimeInterval = 3 * 60 * 60
    private static let cacheKey = "weatherCache"

    init(settings: SettingsStore, client: WeatherFetching = OpenMeteoClient(),
         location: LocationProviding = LocationProvider(), scheduler: Scheduler? = nil,
         defaults: UserDefaults = .standard) {
        self.settings = settings; self.client = client; self.location = location
        self.scheduler = scheduler ?? MainQueueScheduler(); self.defaults = defaults
        self.locationAuthorization = location.authorization()
    }

    /// Screenshot mode: shows `snapshot` instead of fetched weather.
    func injectDemo(_ snapshot: WeatherSnapshot) {
        current = snapshot
    }

    func start() {
        guard !started else { return }
        started = true
        location.onAuthorizationChange = { [weak self] state in
            MainActor.assumeIsolated {
                guard let self, state != self.locationAuthorization else { return }
                self.locationAuthorization = state
                if state == .granted { self.refresh() }
            }
        }
        wakeToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        apply()
    }

    func stop() {
        guard started else { return }
        started = false
        location.onAuthorizationChange = nil
        if let wakeToken { NSWorkspace.shared.notificationCenter.removeObserver(wakeToken) }
        wakeToken = nil
        refreshTimer?.cancel(); refreshTimer = nil
        cityTimer?.cancel(); cityTimer = nil
        applied = nil
    }

    func settingsChanged() {
        guard started else { return }
        let s = settings.settings
        guard applied?.enabled != s.enableWeather || applied?.city != s.weatherCity else { return }
        apply()
    }

    private func apply() {
        let s = settings.settings
        let old = applied
        applied = (s.enableWeather, s.weatherCity)
        guard s.enableWeather else {
            refreshTimer?.cancel(); refreshTimer = nil
            current = nil
            return
        }
        if old?.enabled == true {
            // Only the city changed: wait until typing pauses.
            cityTimer?.cancel()
            cityTimer = scheduler.schedule(after: 1.5) { [weak self] in self?.refresh() }
            return
        }
        do {
            if current == nil, let cached = loadCache(), cached.isFresh(at: Date(), maxAge: Self.maxAge) {
                current = cached
            }
            // A cache younger than the refresh interval is good enough; refresh when it ages out.
            if let current, current.isFresh(at: Date(), maxAge: Self.refreshInterval) {
                scheduleRefresh(after: Self.refreshInterval - Date().timeIntervalSince(current.fetchedAt))
                return
            }
        }
        refresh()
    }

    func requestLocationAccess() {
        switch location.authorization() {
        case .notDetermined:
            location.requestAuthorization()
        case .denied, .restricted:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                NSWorkspace.shared.open(url)
            }
        case .granted:
            refresh()
        }
    }

    /// Temperature in the unit chosen in settings, e.g. "21°".
    func formatted(_ celsius: Double) -> String {
        TemperatureFormat.string(celsius, unit: settings.settings.temperatureUnit)
    }

    // MARK: Fetching

    func refresh() {
        guard started, settings.settings.enableWeather else { return }
        scheduleRefresh(after: Self.refreshInterval)
        if let current, !current.isFresh(at: Date(), maxAge: Self.maxAge) { self.current = nil }
        guard !inFlight else { return }
        inFlight = true
        locationAuthorization = location.authorization()
        if locationAuthorization == .granted {
            location.currentLocation { [weak self] coordinate in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard let coordinate else { self.fetchForCity(); return }
                    self.location.placeName(for: coordinate) { [weak self] name in
                        MainActor.assumeIsolated { self?.fetch(at: coordinate, name: name) }
                    }
                }
            }
        } else {
            fetchForCity()
        }
    }

    private func fetchForCity() {
        let city = settings.settings.weatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !city.isEmpty else {
            log.info("No location access and no city set; weather unavailable")
            inFlight = false
            return
        }
        if let cityCache, cityCache.name == city {
            fetch(at: cityCache.place.coordinate, name: cityCache.place.name)
            return
        }
        Task { [weak self, client] in
            do {
                let place = try await client.geocode(city)
                guard let self else { return }
                guard let place else {
                    self.log.info("City not found for weather")
                    self.inFlight = false
                    return
                }
                self.cityCache = (city, place)
                self.fetch(at: place.coordinate, name: place.name)
            } catch {
                self?.log.error("Geocoding failed: \(error.localizedDescription, privacy: .public)")
                self?.inFlight = false
            }
        }
    }

    private func fetch(at coordinate: GeoCoordinate, name: String?) {
        Task { [weak self, client] in
            defer { self?.inFlight = false }
            do {
                let snapshot = try await client.forecast(at: coordinate, locationName: name)
                guard let self, self.started, self.settings.settings.enableWeather else { return }
                self.current = snapshot
                self.saveCache(snapshot)
            } catch {
                self?.log.error("Weather fetch failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func scheduleRefresh(after delay: TimeInterval) {
        refreshTimer?.cancel()
        refreshTimer = scheduler.schedule(after: max(1, delay)) { [weak self] in self?.refresh() }
    }

    // MARK: Cache

    private func loadCache() -> WeatherSnapshot? {
        guard let data = defaults.data(forKey: Self.cacheKey) else { return nil }
        return try? JSONDecoder().decode(WeatherSnapshot.self, from: data)
    }

    private func saveCache(_ snapshot: WeatherSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) { defaults.set(data, forKey: Self.cacheKey) }
    }
}

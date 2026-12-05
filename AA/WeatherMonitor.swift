// WeatherMonitor.swift
// Singularity-specific: weather for the top bar (PLAN.md §27) from
// Open-Meteo (free, no key; data CC BY 4.0). The place is this Mac's
// location when Location Services allows it, else the city typed in
// Settings (looked up with Open-Meteo's geocoding). Polled every 30 min.
// URL building and parsing live in WeatherData.swift (tested headless).

import AppKit
import Combine
import CoreLocation
import Foundation

@MainActor
final class WeatherMonitor: NSObject, ObservableObject {
    static let shared = WeatherMonitor()

    @Published private(set) var now: WeatherNow?
    @Published private(set) var place: WeatherPlace?
    /// Why there is no weather, for Settings and the chip's tooltip.
    @Published private(set) var problem: String?
    @Published private(set) var locationStatus: CLAuthorizationStatus = .notDetermined

    static let pollInterval: TimeInterval = 30 * 60

    private var timer: Timer?
    private let location = CLLocationManager()
    private var located: WeatherPlace?
    private var started = false

    private override init() {
        super.init()
        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyKilometer
        locationStatus = location.authorizationStatus
    }

    static var unit: TemperatureUnit {
        if let unit = TemperatureUnit(rawValue: Settings.string(.weatherUnit)) { return unit }
        return Locale.current.measurementSystem == .us ? .fahrenheit : .celsius
    }

    func start() {
        guard !started else { return }
        started = true
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.refresh() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    func stop() {
        started = false
        timer?.invalidate()
        timer = nil
    }

    /// Settings changed (city, unit, location on/off) or a manual refresh.
    func refresh() {
        guard started else { return }
        if Settings.bool(.weatherUseLocation) {
            switch location.authorizationStatus {
            case .notDetermined:
                location.requestWhenInUseAuthorization()   // the delegate calls back
                return
            case .authorized, .authorizedAlways:
                location.requestLocation()                 // the delegate calls back
                return
            default:
                break                                      // refused: city fallback
            }
        }
        Task { await refreshFromCity() }
    }

    private func refreshFromCity() async {
        let city = Settings.string(.weatherCity).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !city.isEmpty else {
            place = nil; now = nil
            problem = Settings.bool(.weatherUseLocation)
                ? "Location is off for Singularity — type a city in Settings → Top Bar"
                : "Type a city in Settings → Top Bar"
            return
        }
        if let cached = Self.cachedPlace(for: city) {
            await fetch(cached)
            return
        }
        guard let url = WeatherData.geocodeURL(city: city),
              let (data, _) = try? await URLSession.shared.data(from: url) else {
            problem = "Offline — no weather"
            return
        }
        guard let found = WeatherData.parseGeocode(data) else {
            place = nil; now = nil
            problem = "Couldn't find “\(city)”"
            return
        }
        Self.cache(found, for: city)
        await fetch(found)
    }

    private func fetch(_ target: WeatherPlace) async {
        let url = WeatherData.forecastURL(latitude: target.latitude, longitude: target.longitude, unit: Self.unit)
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let parsed = WeatherData.parseForecast(data) else {
            problem = "Offline — no weather"
            return
        }
        place = target
        now = parsed
        problem = nil
    }

    // The geocoded city is remembered so a restart doesn't look it up again.
    private static func cachedPlace(for city: String) -> WeatherPlace? {
        guard let data = UserDefaults.standard.data(forKey: "weatherCityPlace"),
              let saved = try? JSONDecoder().decode([String: WeatherPlace].self, from: data) else { return nil }
        return saved[city.lowercased()]
    }

    private static func cache(_ place: WeatherPlace, for city: String) {
        let data = try? JSONEncoder().encode([city.lowercased(): place])
        UserDefaults.standard.set(data, forKey: "weatherCityPlace")
    }

    fileprivate func gotLocation(_ coordinate: CLLocationCoordinate2D, name: String) {
        let found = WeatherPlace(name: name, latitude: coordinate.latitude, longitude: coordinate.longitude)
        located = found
        Task { await fetch(found) }
    }

    fileprivate func locationFailed() {
        if let located { Task { await fetch(located) } } else { Task { await refreshFromCity() } }
    }

    fileprivate func authorizationChanged(_ status: CLAuthorizationStatus) {
        locationStatus = status
        if started { refresh() }
    }
}

extension WeatherMonitor: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.authorizationChanged(status) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let coordinate = last.coordinate
        CLGeocoder().reverseGeocodeLocation(last) { marks, _ in
            let name = marks?.first.flatMap { $0.locality ?? $0.name } ?? "Here"
            Task { @MainActor in WeatherMonitor.shared.gotLocation(coordinate, name: name) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in WeatherMonitor.shared.locationFailed() }
    }
}

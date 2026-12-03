import CoreLocation
import Foundation

/// Cuaca saat ini untuk widget kalender (Open-Meteo, tanpa API key) berdasarkan lokasi Mac.
@MainActor
final class WeatherService: NSObject, ObservableObject {
    static let shared = WeatherService()

    @Published private(set) var temperature: Double?
    /// Label kondisi (bahasa Inggris, mengikuti desain: "cloudy", "clear", ...).
    @Published private(set) var condition: String?
    @Published private(set) var symbol = "cloud.fill"
    @Published private(set) var isAuthorized = false

    private let manager = CLLocationManager()
    private var lastFetch: Date?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Dipanggil saat widget tampil & berkala; ambil ulang paling sering tiap 30 menit.
    func refreshIfNeeded(force: Bool = false) {
        // Jangan memunculkan dialog izin lokasi saat tes CI.
        guard !E2E.enabled, !SnapshotRenderer.isRequested else { return }
        if !force, let lastFetch, Date().timeIntervalSince(lastFetch) < 1800 { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            isAuthorized = false
        default:
            isAuthorized = true
            manager.requestLocation()
        }
    }

    fileprivate func fetch(latitude: Double, longitude: Double) async {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.3f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.3f", longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code")
        ]
        guard let url = components.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(OpenMeteoResponse.self, from: data) else { return }
        temperature = response.current.temperature_2m
        let described = Self.describe(code: response.current.weather_code)
        condition = described.0
        symbol = described.1
        lastFetch = Date()
    }

    /// Kode cuaca WMO → label & SF Symbol.
    static func describe(code: Int) -> (String, String) {
        switch code {
        case 0: return ("clear", "sun.max.fill")
        case 1, 2: return ("partly cloudy", "cloud.sun.fill")
        case 3: return ("cloudy", "cloud.fill")
        case 45, 48: return ("foggy", "cloud.fog.fill")
        case 51...57: return ("drizzle", "cloud.drizzle.fill")
        case 61...67, 80...82: return ("rainy", "cloud.rain.fill")
        case 71...77, 85, 86: return ("snowy", "cloud.snow.fill")
        case 95...99: return ("stormy", "cloud.bolt.rain.fill")
        default: return ("cloudy", "cloud.fill")
        }
    }
}

extension WeatherService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in WeatherService.shared.refreshIfNeeded(force: true) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        let latitude = coordinate.latitude, longitude = coordinate.longitude
        Task { @MainActor in await WeatherService.shared.fetch(latitude: latitude, longitude: longitude) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

private struct OpenMeteoResponse: Decodable {
    struct Current: Decodable {
        let temperature_2m: Double
        let weather_code: Int
    }
    let current: Current
}

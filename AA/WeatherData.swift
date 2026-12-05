// WeatherData.swift
// Singularity-specific: weather for the customisable top bar (PLAN.md §27).
// Foundation-only so SingularityHooksTest can cover it.

import Foundation

struct WeatherPlace: Codable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
}

struct WeatherNow: Equatable {
    var temperature: Double
    var code: Int
    var isDay: Bool
    var high: Double?
    var low: Double?
}

enum TemperatureUnit: String, CaseIterable {
    case celsius
    case fahrenheit
}

enum WeatherData {
    /// https://api.open-meteo.com/v1/forecast?latitude=<lat>&longitude=<lon>&current=temperature_2m,weather_code,is_day
    /// &daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=auto&temperature_unit=<celsius|fahrenheit>
    /// Coordinates with exactly 4 decimals, POSIX ("." decimal point).
    static func forecastURL(latitude: Double, longitude: Double, unit: TemperatureUnit) -> URL {
        let locale = Locale(identifier: "en_US_POSIX")
        let lat = String(format: "%.4f", locale: locale, latitude)
        let lon = String(format: "%.4f", locale: locale, longitude)
        let string = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)"
            + "&current=temperature_2m,weather_code,is_day"
            + "&daily=temperature_2m_max,temperature_2m_min"
            + "&forecast_days=1&timezone=auto&temperature_unit=\(unit.rawValue)"
        return URL(string: string)!
    }

    /// https://geocoding-api.open-meteo.com/v1/search?name=<city>&count=1&language=en&format=json
    /// built with URLComponents; nil when the trimmed city is empty.
    static func geocodeURL(city: String) -> URL? {
        let name = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json"),
        ]
        return components.url
    }

    /// current.temperature_2m (number), current.weather_code (int), current.is_day (0/1),
    /// daily.temperature_2m_max[0] / _min[0] (optional). nil when temperature or code is missing
    /// or the data isn't JSON.
    static func parseForecast(_ data: Data) -> WeatherNow? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let current = root["current"] as? [String: Any],
              let temperature = number(current["temperature_2m"]),
              let code = number(current["weather_code"]) else { return nil }

        var isDay = false
        if let flag = current["is_day"] as? Bool {
            isDay = flag
        } else if let day = number(current["is_day"]) {
            isDay = day != 0
        }

        var high: Double?
        var low: Double?
        if let daily = root["daily"] as? [String: Any] {
            if let highs = daily["temperature_2m_max"] as? [Any], let first = highs.first {
                high = number(first)
            }
            if let lows = daily["temperature_2m_min"] as? [Any], let first = lows.first {
                low = number(first)
            }
        }
        return WeatherNow(temperature: temperature, code: Int(code), isDay: isDay,
                          high: high, low: low)
    }

    /// results[0]: name, latitude, longitude, country (optional) → name "Name, Country" (just
    /// "Name" without a country). nil when there are no results.
    static func parseGeocode(_ data: Data) -> WeatherPlace? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let results = root["results"] as? [[String: Any]],
              let first = results.first,
              let name = first["name"] as? String,
              let latitude = number(first["latitude"]),
              let longitude = number(first["longitude"]) else { return nil }
        var label = name
        if let country = first["country"] as? String, !country.isEmpty {
            label += ", " + country
        }
        return WeatherPlace(name: label, latitude: latitude, longitude: longitude)
    }

    /// WMO weather code → SF Symbol.
    static func symbol(code: Int, isDay: Bool) -> String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61, 63, 66, 80, 81: return "cloud.rain.fill"
        case 65, 67, 82: return "cloud.heavyrain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95: return "cloud.bolt.fill"
        case 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    /// WMO weather code → text description.
    static func description(code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mainly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55: return "Drizzle"
        case 56, 57: return "Freezing drizzle"
        case 61, 63: return "Rain"
        case 65: return "Heavy rain"
        case 66, 67: return "Freezing rain"
        case 71, 73, 75: return "Snow"
        case 77: return "Snow grains"
        case 80, 81, 82: return "Rain showers"
        case 85, 86: return "Snow showers"
        case 95: return "Thunderstorm"
        case 96, 99: return "Thunderstorm with hail"
        default: return "Unknown"
        }
    }

    /// Rounded, "°" appended.
    static func temperatureLabel(_ value: Double) -> String {
        "\(Int(value.rounded()))°"
    }

    private static func number(_ value: Any?) -> Double? {
        guard let value, !(value is NSNull),
              let ns = value as? NSNumber,
              CFGetTypeID(ns) != CFBooleanGetTypeID() else { return nil }
        return ns.doubleValue
    }
}

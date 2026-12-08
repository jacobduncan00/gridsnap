import Foundation
import GridSnapCore

/// Observable, UserDefaults-backed settings. Everything lives in one Codable blob.
final class SettingsStore: ObservableObject {
    private static let defaultsKey = "GridSnap.settings.v1"

    @Published var value: AppSettings {
        didSet { save() }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            value = decoded
        } else {
            value = AppSettings()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}

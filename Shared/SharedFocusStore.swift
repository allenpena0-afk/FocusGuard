import Foundation
import FamilyControls
import ManagedSettings

extension ManagedSettingsStore.Name {
    static let focusGuardDaily = Self("com.tuempresa.FocusGuard.dailyStore")
}

enum ProtectedAppRule: String, CaseIterable, Identifiable, Sendable {
    case googleSearch = "com.google.GoogleMobile"
    case googleChrome = "com.google.chrome.ios"
    case whatsApp = "net.whatsapp.WhatsApp"
    case gmail = "com.google.Gmail"

    var id: String { rawValue }
    var bundleIdentifier: String { rawValue }

    var displayName: String {
        switch self {
        case .googleSearch: "Google (Buscador)"
        case .googleChrome: "Google Chrome"
        case .whatsApp: "WhatsApp"
        case .gmail: "Gmail"
        }
    }

    var systemSymbol: String {
        switch self {
        case .googleSearch: "magnifyingglass.circle.fill"
        case .googleChrome: "globe"
        case .whatsApp: "message.fill"
        case .gmail: "envelope.fill"
        }
    }

    static func isProtected(bundleIdentifier: String) -> Bool {
        allCases.contains { $0.rawValue.caseInsensitiveCompare(bundleIdentifier) == .orderedSame }
    }
}

final class SharedFocusStore: @unchecked Sendable {
    static let shared = SharedFocusStore()
    static let appGroupIdentifier = "group.com.focusguard.app"

    private enum Keys {
        static let dailySelectionData = "focusguard.dailySelection.data"
        static let protectedWhitelistData = "focusguard.protectedWhitelist.data"
        static let confirmedDateKey = "focusguard.confirmedDateKey"
    }

    private let defaults: UserDefaults

    private init() {
        self.defaults = UserDefaults(suiteName: Self.appGroupIdentifier) ?? .standard
    }

    // MARK: - Selección diaria (AppStorage / UserDefaults compartido)

    func saveDailySelection(_ selection: FamilyActivitySelection) {
        let sanitized = sanitizedSelection(from: selection)
        if let data = try? JSONEncoder().encode(sanitized) {
            defaults.set(data, forKey: Keys.dailySelectionData)
        }
    }

    func loadDailySelection() -> FamilyActivitySelection {
        guard let data = defaults.data(forKey: Keys.dailySelectionData),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
            return FamilyActivitySelection()
        }
        return sanitizedSelection(from: selection)
    }

    // MARK: - Lista blanca obligatoria (Google, Chrome, WhatsApp, Gmail)

    func saveProtectedWhitelistSelection(_ selection: FamilyActivitySelection) {
        if let data = try? JSONEncoder().encode(selection) {
            defaults.set(data, forKey: Keys.protectedWhitelistData)
        }
    }

    func loadProtectedWhitelistSelection() -> FamilyActivitySelection {
        guard let data = defaults.data(forKey: Keys.protectedWhitelistData),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
            return FamilyActivitySelection()
        }
        return selection
    }

    /// Excluye explícitamente los ApplicationToken de las 4 apps protegidas
    /// antes de pasarlos a ManagedSettingsStore.
    func filteredApplicationTokens(from selection: FamilyActivitySelection) -> Set<ApplicationToken> {
        let protectedTokens = loadProtectedWhitelistSelection().applicationTokens
        return selection.applicationTokens.subtracting(protectedTokens)
    }

    func sanitizedSelection(from selection: FamilyActivitySelection) -> FamilyActivitySelection {
        var copy = selection
        let protectedTokens = loadProtectedWhitelistSelection().applicationTokens
        copy.applicationTokens = selection.applicationTokens.subtracting(protectedTokens)
        return copy
    }

    // MARK: - Confirmación matutina por fecha

    func markConfirmedForToday(date: Date = Date()) {
        defaults.set(dateKey(for: date), forKey: Keys.confirmedDateKey)
    }

    func isConfirmedForToday(on date: Date = Date()) -> Bool {
        defaults.string(forKey: Keys.confirmedDateKey) == dateKey(for: date)
    }

    func clearConfirmationForTesting() {
        defaults.removeObject(forKey: Keys.confirmedDateKey)
    }

    private func dateKey(for date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }
}

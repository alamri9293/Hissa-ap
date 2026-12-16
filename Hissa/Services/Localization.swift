import Foundation

/// Keys used with UserDefaults / @AppStorage across the app.
enum SettingsKeys {
    static let userName = "hissa.userName"
    static let language = "hissa.language"
    static let geminiModel = "hissa.geminiModel"
    static let haptics = "hissa.haptics"

    static let defaultModel = "gemini-2.5-flash"
    static let fallbackModel = "gemini-3.8-flash"
    static let modelPresets = ["gemini-2.5-flash", "gemini-3.8-flash", "gemini-3.5-flash-lite"]
}

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case arabic = "ar"
    case english = "en"

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .system: return "settings.language.system"
        case .arabic: return "settings.language.arabic"
        case .english: return "settings.language.english"
        }
    }
}

/// Resolves the bundle for the language chosen in Settings (or the device language),
/// so the whole interface can switch between Arabic and English without a relaunch.
final class LocalizationBundle: @unchecked Sendable {
    static let shared = LocalizationBundle()

    private let lock = NSLock()
    private var cachedCode: String?
    private var cachedBundle: Bundle = .main

    private init() {}

    func bundle() -> Bundle {
        let code = Self.resolvedLanguageCode()
        lock.lock()
        defer { lock.unlock() }
        if code == cachedCode {
            return cachedBundle
        }
        let resolved: Bundle
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"), let languageBundle = Bundle(path: path) {
            resolved = languageBundle
        } else {
            resolved = .main
        }
        cachedCode = code
        cachedBundle = resolved
        return resolved
    }

    static func resolvedLanguageCode() -> String {
        let raw = UserDefaults.standard.string(forKey: SettingsKeys.language) ?? AppLanguage.system.rawValue
        switch AppLanguage(rawValue: raw) ?? .system {
        case .arabic:
            return "ar"
        case .english:
            return "en"
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("ar") ? "ar" : "en"
        }
    }

    static var isRTL: Bool { resolvedLanguageCode() == "ar" }
}

/// Localized string for a key.
func L(_ key: String) -> String {
    LocalizationBundle.shared.bundle().localizedString(forKey: key, value: key, table: nil)
}

/// Localized format string filled with arguments.
func LF(_ key: String, _ arguments: CVarArg...) -> String {
    let locale = Locale(identifier: LocalizationBundle.resolvedLanguageCode())
    return String(format: L(key), locale: locale, arguments: arguments)
}

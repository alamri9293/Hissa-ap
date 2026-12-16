import Foundation
import Security

/// Minimal generic-password Keychain wrapper. Needs no special entitlement.
enum KeychainStore {
    private static var service: String {
        (Bundle.main.bundleIdentifier ?? "com.hissa.app") + ".secrets"
    }

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    @discardableResult
    static func set(_ value: String, account: String) -> Bool {
        let query = baseQuery(account: account)
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return true }
        var attributes = query
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    static func get(account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String) {
        SecItemDelete(baseQuery(account: account) as CFDictionary)
    }
}

/// Where the Gemini API key lives. The Keychain is preferred; if a re-signing tool
/// leaves the app without Keychain access, the key falls back to local app storage.
enum SecretStore {
    enum Location: Sendable {
        case keychain
        case localFallback
        case none
    }

    private static let account = "gemini-api-key"
    private static let fallbackDefaultsKey = "hissa.geminiKey.fallback"

    static func apiKey() -> String? {
        if let key = KeychainStore.get(account: account), !key.isEmpty {
            return key
        }
        if let fallback = UserDefaults.standard.string(forKey: fallbackDefaultsKey), !fallback.isEmpty {
            return fallback
        }
        return nil
    }

    static var location: Location {
        if let key = KeychainStore.get(account: account), !key.isEmpty { return .keychain }
        if let fallback = UserDefaults.standard.string(forKey: fallbackDefaultsKey), !fallback.isEmpty { return .localFallback }
        return .none
    }

    @discardableResult
    static func setAPIKey(_ rawKey: String) -> Location {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            clear()
            return .none
        }
        if KeychainStore.set(key, account: account) {
            UserDefaults.standard.removeObject(forKey: fallbackDefaultsKey)
            return .keychain
        }
        UserDefaults.standard.set(key, forKey: fallbackDefaultsKey)
        return .localFallback
    }

    static func clear() {
        KeychainStore.delete(account: account)
        UserDefaults.standard.removeObject(forKey: fallbackDefaultsKey)
    }
}

import Foundation
import Security

/// API keys live in the macOS Keychain, never in the app's files.
enum AIKeychain {
    private static let service = "app.vela.portfolio.ai"

    private static func baseQuery(_ provider: AIProvider) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.rawValue,
        ]
    }

    @discardableResult
    static func save(_ key: String, for provider: AIProvider) -> Bool {
        let query = baseQuery(provider)
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrLabel as String] = "Vela – \(provider.name) API key"
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func load(_ provider: AIProvider) -> String? {
        var query = baseQuery(provider)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8),
              !key.isEmpty
        else { return nil }
        return key
    }

    static func delete(_ provider: AIProvider) {
        SecItemDelete(baseQuery(provider) as CFDictionary)
    }
}

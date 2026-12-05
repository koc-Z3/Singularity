// KeychainStore.swift
// Singularity-specific: secure storage for user-supplied API keys
// (round-2 task 7). Generic passwords under Singularity's own service —
// values never touch UserDefaults, files, or logs. Reading/writing our
// own items needs no keychain authorization prompt.

import Foundation
import Security

enum KeychainStore {
    /// Service attribute for every Singularity-owned item.
    static let service = "io.github.koc-z3.singularity"

    /// Well-known key slots (the account attribute).
    static let anthropicAPIKeyAccount = "anthropic-api-key"
    static let openAIAPIKeyAccount = "openai-api-key"

    static func read(_ account: String, service: String = service) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecReturnData as String: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func exists(_ account: String, service: String = service) -> Bool {
        read(account, service: service) != nil
    }

    /// Add or update. Returns false on any Security-framework error.
    @discardableResult
    static func write(_ account: String, value: String, service: String = service) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let update: [String: Any] = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            // Available after first unlock so a login-time launch of the
            // app can still read its keys; never synced off this Mac.
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            status = SecItemAdd(add as CFDictionary, nil)
        }
        return status == errSecSuccess
    }

    /// Returns true when the item is gone afterwards (deleting a
    /// missing item counts as success).
    @discardableResult
    static func delete(_ account: String, service: String = service) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

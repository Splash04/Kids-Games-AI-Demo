//
//  KeychainHelper.swift
//  KidsGamesApp
//
//  Minimal generic-password Keychain wrapper. Used for the parental PIN,
//  which must live in the Keychain (hardware-backed, excluded from
//  unencrypted backups) — never in SwiftData/CloudKit/UserDefaults.
//  See .okf/architecture/service-contracts.md.
//

import Foundation
import Security

/// A Keychain read that tells "nothing saved" apart from "could not read" (KG-094).
enum KeychainLookup: Equatable {
    case found(Data)
    case missing
    case failed(OSStatus)
}

enum KeychainHelper {
    private static let service = "com.example.kidsgames"

    /// Updates the item in place, or adds it; a failed write never deletes what was there (KG-094).
    /// Returns whether the data was stored.
    @discardableResult
    static func save(_ data: Data, key: String) -> Bool {
        let match: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        let updated = SecItemUpdate(match as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard updated == errSecItemNotFound else { return updated == errSecSuccess }
        var add = match
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        add[kSecValueData as String] = data
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func read(key: String) -> Data? {
        if case let .found(data) = lookup(key: key) { return data }
        return nil
    }

    static func lookup(key: String) -> KeychainLookup {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess: return (result as? Data).map(KeychainLookup.found) ?? .failed(errSecDecode)
        case errSecItemNotFound: return .missing
        default: return .failed(status)
        }
    }

    static func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}

//
//  PINStore.swift
//  KidsGamesApp
//
//  Parental PIN storage (Feature 5). The salted hash lives in the iOS
//  Keychain — never SwiftData/CloudKit/UserDefaults, per .okf/architecture/service-contracts.md
//  §Security & Privacy.
//
//  Note: the docs mention bcrypt; Apple's CryptoKit has no bcrypt, and the
//  "no third-party dependencies unless justified" rule wins here, so this
//  uses salted SHA-256 (random 16-byte salt) stored alongside the digest.
//

import CryptoKit
import Foundation

enum PINStore {
    private static let key = "parental-pin"
    private static let saltLength = 16

    static var isPINSet: Bool {
        KeychainHelper.read(key: key) != nil
    }

    static func setPIN(_ pin: String) {
        var salt = Data(count: saltLength)
        _ = salt.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return errSecAllocate }
            return SecRandomCopyBytes(kSecRandomDefault, saltLength, base)
        }
        KeychainHelper.save(salt + hash(pin, salt: salt), key: key)
    }

    static func validate(_ pin: String) -> Bool {
        guard let stored = KeychainHelper.read(key: key), stored.count > saltLength else { return false }
        let salt = stored.prefix(saltLength)
        let digest = stored.dropFirst(saltLength)
        return hash(pin, salt: Data(salt)) == Data(digest)
    }

    static func reset() {
        KeychainHelper.delete(key: key)
    }

    private static func hash(_ pin: String, salt: Data) -> Data {
        Data(SHA256.hash(data: salt + Data(pin.utf8)))
    }
}

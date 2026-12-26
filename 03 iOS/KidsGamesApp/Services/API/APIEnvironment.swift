//
//  APIEnvironment.swift
//  KidsGamesApp
//
//  Reads API base URL and publishable key from Info.plist (populated via
//  03 iOS/Config/API.xcconfig). Missing or empty values mean "API disabled",
//  which is a normal offline-first state — never an error.
//

import Foundation
import KidsGamesAPIClient

nonisolated struct APIEnvironment: Sendable, Equatable {
    static let baseURLInfoKey = "KGAPIBaseURL"
    static let publishableKeyInfoKey = "KGAPIPublishableKey"

    /// Validated Supabase project origin (e.g. `https://example.supabase.co`).
    let baseURL: URL
    /// Fully resolved Edge Functions base URL (`<baseURL>/functions/v1`).
    let serverURL: URL
    /// Public/publishable client key (never a service-role key).
    let publishableKey: String

    static func fromBundle(_ bundle: Bundle = .main) -> APIEnvironment? {
        configured(
            baseURL: bundle.object(forInfoDictionaryKey: baseURLInfoKey) as? String,
            publishableKey: bundle.object(forInfoDictionaryKey: publishableKeyInfoKey) as? String
        )
    }

    static func configured(baseURL rawBaseURL: String?, publishableKey rawKey: String?) -> APIEnvironment? {
        guard let origin = normalizedValue(rawBaseURL),
              let key = normalizedValue(rawKey) else {
            return nil
        }

        let trimmedOrigin = origin.hasSuffix("/") ? String(origin.dropLast()) : origin
        guard let url = URL(string: trimmedOrigin),
              isAllowedOrigin(url),
              let serverURL = try? Servers.Server1.url(base: trimmedOrigin) else {
            return nil
        }

        return APIEnvironment(baseURL: url, serverURL: serverURL, publishableKey: key)
    }

    private static func normalizedValue(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.hasPrefix("$(") else {
            return nil
        }
        return trimmed
    }

    private static func isAllowedOrigin(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            return false
        }
        if scheme == "https" { return true }
        // Allow plain HTTP solely for the local development stack on loopback.
        return scheme == "http" && (host == "127.0.0.1" || host == "localhost")
    }
}

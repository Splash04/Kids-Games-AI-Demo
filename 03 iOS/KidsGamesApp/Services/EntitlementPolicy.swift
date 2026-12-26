//
//  EntitlementPolicy.swift
//  KidsGamesApp
//
//  Who has paid access (KG-012), as one pure decision over the App Store's current entitlements and
//  the last verified one the app cached. Only a verified, unrevoked, unexpired transaction of this
//  app's products grants access. When the App Store answers with unverified results only, the cached
//  verified entitlement keeps access until the date it would have expired, never longer; a user who
//  was never verified gets nothing. StoreKit itself keeps Apple's billing grace period in the
//  entitlements and drops billing retry, refunds and revocations. Contract: .okf/features/subscription.md.
//

import Foundation

nonisolated enum EntitlementState: Equatable, Sendable {
    case none
    case active(productID: String, expiresAt: Date?, isTrial: Bool)
    /// Only unverified answers: the last verified entitlement holds until `until`.
    case grace(productID: String, until: Date)

    var grantsAccess: Bool { self != .none }
}

/// The last verified entitlement, as the app cached it.
nonisolated struct CachedEntitlement: Equatable, Sendable {
    let productID: String
    let expiresAt: Date?
    let isTrial: Bool
    let verifiedAt: Date
}

nonisolated enum EntitlementPolicy {
    static func access(
        entitlements: [StoreEntitlement], cache: CachedEntitlement?, productIDs: Set<String>, now: Date
    ) -> EntitlementState {
        let current = entitlements.filter {
            productIDs.contains($0.productID) && $0.revokedAt == nil && ($0.expiresAt.map { $0 > now } ?? true)
        }
        let verified = current.filter(\.isVerified)
        if let best = verified.max(by: { ($0.expiresAt ?? .distantFuture) < ($1.expiresAt ?? .distantFuture) }) {
            return .active(productID: best.productID, expiresAt: best.expiresAt, isTrial: best.isTrial)
        }
        // Something unverified answered: hold the last verified entitlement, but only to its own end.
        guard !current.isEmpty, let cache, productIDs.contains(cache.productID),
              let until = cache.expiresAt, until > now else { return .none }
        return .grace(productID: cache.productID, until: until)
    }
}

//
//  StoreClient.swift
//  KidsGamesApp
//
//  The App Store, behind a protocol (KG-012): products, purchase, the current entitlements, the
//  stream of transaction updates and restore. `AppStoreClient` (its own file) is StoreKit 2; tests use
//  `FakeStoreClient`. Plain value types cross the boundary, so the service and its policy never touch
//  StoreKit types.
//

import Foundation

/// A product as the paywall shows it; every text comes from the App Store.
nonisolated struct StoreProduct: Equatable, Sendable, Identifiable {
    let id: String
    let displayName: String
    let displayPrice: String
    let price: Decimal
    /// This Apple ID can still take the free-trial introductory offer.
    let offersFreeTrial: Bool
}

/// One transaction that may give access, verified or not.
nonisolated struct StoreEntitlement: Equatable, Sendable {
    let productID: String
    let transactionID: UInt64
    let isVerified: Bool
    let purchasedAt: Date
    let expiresAt: Date?
    let revokedAt: Date?
    /// Bought through the free-trial introductory offer.
    let isTrial: Bool
    /// Raw StoreKit 2 JWS representation for server entitlement verification (KG-121).
    let jwsRepresentation: String?

    init(
        productID: String,
        transactionID: UInt64,
        isVerified: Bool,
        purchasedAt: Date,
        expiresAt: Date?,
        revokedAt: Date?,
        isTrial: Bool,
        jwsRepresentation: String? = nil
    ) {
        self.productID = productID
        self.transactionID = transactionID
        self.isVerified = isVerified
        self.purchasedAt = purchasedAt
        self.expiresAt = expiresAt
        self.revokedAt = revokedAt
        self.isTrial = isTrial
        self.jwsRepresentation = jwsRepresentation
    }
}

nonisolated enum PurchaseOutcome: Equatable, Sendable {
    /// Verified and finished: the entitlement is current.
    case purchased(StoreEntitlement)
    /// Waiting for approval (Ask to Buy) or a payment step outside the app; an update follows.
    case pending
    case cancelled
    /// The App Store answered with a transaction that failed verification: no access.
    case unverified
    case failed(String)

    /// Only a verified purchase changes access; every other outcome leaves it as it was.
    var changesAccess: Bool {
        if case .purchased = self { return true }
        return false
    }
}

protocol StoreClient {
    func products(for ids: [String]) async throws -> [StoreProduct]
    func purchase(_ productID: String) async throws -> PurchaseOutcome
    func currentEntitlements() async -> [StoreEntitlement]
    /// Every transaction update for the app's life (renewal, expiry, refund, approval).
    func updates() -> AsyncStream<StoreEntitlement>
    /// Restore Purchases: asks the App Store to sync this Apple ID's transactions.
    func sync() async throws
}

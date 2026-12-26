//
//  FakeStoreClient.swift
//  KidsGamesAppTests
//
//  A scripted App Store for subscription tests (KG-012): a fixed catalogue, the current
//  entitlements, the next purchase's outcome, a count of restores and a hand-driven update stream.
//

import Foundation
@testable import KidsGamesApp

@MainActor
final class FakeStoreClient: StoreClient {
    static let start = Date(timeIntervalSince1970: 1_800_000_000)

    var catalog = [
        StoreProduct(id: StoreConfiguration.monthlyProductID, displayName: "Monthly", displayPrice: "$2.99",
                     price: Decimal(string: "2.99") ?? 0, offersFreeTrial: true),
        StoreProduct(id: StoreConfiguration.yearlyProductID, displayName: "Yearly", displayPrice: "$14.99",
                     price: Decimal(string: "14.99") ?? 0, offersFreeTrial: true)
    ]
    var entitlements: [StoreEntitlement] = []
    var nextPurchase: PurchaseOutcome = .cancelled
    var purchaseError: (any Error)?
    var syncError: (any Error)?
    private(set) var syncCount = 0
    private var continuation: AsyncStream<StoreEntitlement>.Continuation?

    /// A verified monthly entitlement that expires `days` after `start`.
    static func monthly(expiringInDays days: Double = 30, verified: Bool = true, revoked: Bool = false,
                        trial: Bool = false) -> StoreEntitlement {
        StoreEntitlement(
            productID: StoreConfiguration.monthlyProductID, transactionID: 1, isVerified: verified,
            purchasedAt: start, expiresAt: start.addingTimeInterval(days * 86_400),
            revokedAt: revoked ? start : nil, isTrial: trial)
    }

    func products(for ids: [String]) async throws -> [StoreProduct] {
        catalog.filter { ids.contains($0.id) }
    }

    func purchase(_ productID: String) async throws -> PurchaseOutcome {
        if let purchaseError { throw purchaseError }
        if case let .purchased(entitlement) = nextPurchase { entitlements.append(entitlement) }
        return nextPurchase
    }

    /// When set, the next read answers with what was current at the call, but only once released:
    /// a slow App Store answer that arrives after a newer one.
    var holdNextRead = false
    private var heldRead: (snapshot: [StoreEntitlement], continuation: CheckedContinuation<[StoreEntitlement], Never>)?

    var hasHeldRead: Bool { heldRead != nil }

    func currentEntitlements() async -> [StoreEntitlement] {
        guard holdNextRead else { return entitlements }
        holdNextRead = false
        let snapshot = entitlements
        return await withCheckedContinuation { heldRead = (snapshot, $0) } // conv:allow concurrency_continuation releaseHeldRead resumes it once
    }

    /// Lets the held read answer, with its old snapshot.
    func releaseHeldRead() {
        guard let held = heldRead else { return }
        heldRead = nil
        held.continuation.resume(returning: held.snapshot)
    }

    func updates() -> AsyncStream<StoreEntitlement> {
        AsyncStream { continuation = $0 }
    }

    func sync() async throws {
        syncCount += 1
        if let syncError { throw syncError }
    }

    /// Sends one transaction update, as the App Store would after a renewal, refund or approval.
    func emit(_ entitlement: StoreEntitlement) {
        continuation?.yield(entitlement)
    }
}

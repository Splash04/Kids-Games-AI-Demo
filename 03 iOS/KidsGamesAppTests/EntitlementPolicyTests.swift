//
//  EntitlementPolicyTests.swift
//  KidsGamesAppTests
//
//  Who has paid access (KG-012): only a verified, unrevoked, unexpired transaction of this app's
//  products grants it; unverified answers keep the last verified entitlement only to its own end;
//  a user never verified gets nothing.
//

import Foundation
@testable import KidsGamesApp
import Testing

@MainActor
struct EntitlementPolicyTests {
    private let now = FakeStoreClient.start.addingTimeInterval(86_400)
    private let ours = Set(StoreConfiguration.productIDs)

    private func access(_ entitlements: [StoreEntitlement], cache: CachedEntitlement? = nil) -> EntitlementState {
        EntitlementPolicy.access(entitlements: entitlements, cache: cache, productIDs: ours, now: now)
    }

    private func cache(expiringInDays days: Double) -> CachedEntitlement {
        CachedEntitlement(productID: StoreConfiguration.monthlyProductID,
                          expiresAt: FakeStoreClient.start.addingTimeInterval(days * 86_400),
                          isTrial: false, verifiedAt: FakeStoreClient.start)
    }

    @Test func aVerifiedCurrentSubscriptionGrantsAccess() {
        let state = access([FakeStoreClient.monthly(trial: true)])
        #expect(state == .active(productID: StoreConfiguration.monthlyProductID,
                                 expiresAt: FakeStoreClient.start.addingTimeInterval(30 * 86_400), isTrial: true))
        #expect(state.grantsAccess)
    }

    @Test func expiredRevokedOrForeignTransactionsGrantNothing() {
        #expect(access([FakeStoreClient.monthly(expiringInDays: 0.5)]) == .none)
        #expect(access([FakeStoreClient.monthly(revoked: true)]) == .none)
        let foreign = StoreEntitlement(productID: "other.app.product", transactionID: 9, isVerified: true,
                                       purchasedAt: FakeStoreClient.start, expiresAt: nil, revokedAt: nil, isTrial: false)
        #expect(access([foreign]) == .none)
        #expect(access([]) == .none)
        #expect(StoreConfiguration.sells(StoreConfiguration.yearlyProductID))
        #expect(!StoreConfiguration.sells(foreign.productID))
    }

    @Test func theLongestVerifiedSubscriptionWins() {
        let yearly = StoreEntitlement(productID: StoreConfiguration.yearlyProductID, transactionID: 2, isVerified: true,
                                      purchasedAt: FakeStoreClient.start,
                                      expiresAt: FakeStoreClient.start.addingTimeInterval(365 * 86_400),
                                      revokedAt: nil, isTrial: false)
        guard case let .active(productID, _, _) = access([FakeStoreClient.monthly(), yearly]) else {
            Issue.record("expected access")
            return
        }
        #expect(productID == StoreConfiguration.yearlyProductID)
    }

    @Test func unverifiedAnswersKeepTheCacheOnlyToItsEnd() {
        let unverified = FakeStoreClient.monthly(verified: false)
        #expect(access([unverified], cache: cache(expiringInDays: 10)) ==
            .grace(productID: StoreConfiguration.monthlyProductID, until: FakeStoreClient.start.addingTimeInterval(10 * 86_400)))
        #expect(access([unverified], cache: cache(expiringInDays: 0.5)) == .none, "an expired cache gives no grace")
        #expect(access([unverified]) == .none, "a user never verified gets nothing")
        #expect(access([], cache: cache(expiringInDays: 10)) == .none, "a clean answer with no subscription ends it")
    }
}

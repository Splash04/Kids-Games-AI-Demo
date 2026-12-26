//
//  SubscriptionServiceTests.swift
//  KidsGamesAppTests
//
//  The subscription service over a scripted App Store (KG-012): a verified purchase unlocks and is
//  cached, every other outcome leaves the games locked, restore syncs then re-checks, an update that
//  revokes ends access, unverified answers fall back to the cache only to its end, new users start
//  on the free tier, and the DEBUG simulation (KG-096) still comes first.
//

import Foundation
@testable import KidsGamesApp
import SwiftData
import Testing

@MainActor
struct SubscriptionServiceTests {
    private struct StoreDown: Error {}

    // Retained for the tests' lifetime: a deallocated container resets its contexts.
    private let container: ModelContainer
    private let userService: DefaultUserService
    private let store = FakeStoreClient()
    private let service: DefaultSubscriptionService

    init() async throws {
        container = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        userService = DefaultUserService(modelContext: container.mainContext)
        try await userService.createOrRestoreUser()
        service = DefaultSubscriptionService(
            userService: userService, container: container, store: store,
            now: { FakeStoreClient.start.addingTimeInterval(86_400) },
            simulationStore: PaymentSimulationStore(key: "SubscriptionServiceTests.\(UUID().uuidString)"))
    }

    private func cachedRows() throws -> [SubscriptionInfo] {
        try ModelContext(container).fetch(FetchDescriptor<SubscriptionInfo>())
    }

    /// Lets the update listener's task run. Snapshot suites can hold the main actor for seconds while
    /// suites run in parallel, so the deadline is generous; the loop ends as soon as the condition holds.
    private func waitUntil(_ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(15)
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func aNewUserStartsOnTheFreeTier() throws {
        let user = try #require(userService.currentUser)
        #expect(user.subscriptionStatus == .free)
        #expect(user.trialEndDate == nil, "the app grants no trial of its own")
        #expect(!service.canAccessGame(.runner))
        #expect(service.canAccessGame(.puzzle))
    }

    @Test func aVerifiedPurchaseUnlocksAndIsCached() async throws {
        store.nextPurchase = .purchased(FakeStoreClient.monthly(trial: true))
        let outcome = await service.purchase(StoreConfiguration.monthlyProductID) // conv:allow kids_purchase_behind_gate test
        #expect(outcome == .purchased(FakeStoreClient.monthly(trial: true)))
        #expect(service.canAccessGame(.runner))
        #expect(userService.currentUser?.subscriptionStatus == .active)
        let row = try #require(try cachedRows().first)
        #expect(row.productID == StoreConfiguration.monthlyProductID && row.isTrialPeriod)
        #expect(row.expiryDate == FakeStoreClient.start.addingTimeInterval(30 * 86_400))
    }

    @Test(arguments: [PurchaseOutcome.pending, .cancelled, .unverified, .failed("declined")])
    func everyOtherOutcomeLeavesTheGamesLocked(outcome: PurchaseOutcome) async throws {
        store.nextPurchase = outcome
        #expect(await service.purchase(StoreConfiguration.yearlyProductID) == outcome) // conv:allow kids_purchase_behind_gate test
        #expect(!service.canAccessGame(.runner))
        #expect(try cachedRows().isEmpty)
        #expect(!outcome.changesAccess)
        #expect(PurchaseOutcome.purchased(FakeStoreClient.monthly()).changesAccess)
    }

    @Test func aThrownPurchaseIsAFailure() async {
        store.purchaseError = StoreDown()
        guard case .failed = await service.purchase(StoreConfiguration.monthlyProductID) else { // conv:allow kids_purchase_behind_gate test
            Issue.record("expected .failed")
            return
        }
        #expect(!service.isSubscriptionActive)
    }

    @Test func restoreSyncsThenReChecks() async throws {
        store.entitlements = [FakeStoreClient.monthly()]
        try await service.restore()
        #expect(store.syncCount == 1)
        #expect(service.isSubscriptionActive)
        store.syncError = StoreDown()
        await #expect(throws: StoreDown.self) { try await service.restore() }
    }

    @Test func anUpdateThatRevokesEndsAccess() async throws {
        store.entitlements = [FakeStoreClient.monthly()]
        await service.refresh()
        #expect(service.isSubscriptionActive)
        service.startListening()
        store.entitlements = [FakeStoreClient.monthly(revoked: true)]
        store.emit(FakeStoreClient.monthly(revoked: true))
        try await waitUntil { !service.isSubscriptionActive }
        #expect(!service.isSubscriptionActive)
        #expect(try cachedRows().isEmpty)
        #expect(userService.currentUser?.subscriptionStatus == .free)
    }

    @Test func aSlowOlderAnswerNeverOverwritesANewerOne() async throws {
        store.entitlements = [FakeStoreClient.monthly()]
        store.holdNextRead = true
        let older = Task { await service.refresh() }
        try await waitUntil { store.hasHeldRead }
        store.entitlements = [FakeStoreClient.monthly(revoked: true)]
        await service.refresh()
        #expect(!service.isSubscriptionActive, "the refund is applied")
        store.releaseHeldRead()
        await older.value
        #expect(!service.isSubscriptionActive, "the older answer from before the refund is dropped")
        #expect(try cachedRows().isEmpty)
    }

    @Test func theListenerNeverKeepsTheServiceAlive() async throws {
        weak var released: DefaultSubscriptionService?
        do {
            let listening = DefaultSubscriptionService(
                userService: userService, container: container, store: store,
                simulationStore: PaymentSimulationStore(key: "SubscriptionServiceTests.\(UUID().uuidString)"))
            listening.startListening()
            released = listening
        }
        store.emit(FakeStoreClient.monthly())
        try await waitUntil { released == nil }
        #expect(released == nil)
    }

    @Test func unverifiedAnswersFallBackToTheCacheOnlyToItsEnd() async throws {
        store.entitlements = [FakeStoreClient.monthly(expiringInDays: 10)]
        await service.refresh()
        store.entitlements = [FakeStoreClient.monthly(expiringInDays: 10, verified: false)]
        await service.refresh()
        #expect(service.entitlement == .grace(productID: StoreConfiguration.monthlyProductID,
                                              until: FakeStoreClient.start.addingTimeInterval(10 * 86_400)))
        #expect(service.isSubscriptionActive)
        #expect(try cachedRows().count == 1, "grace keeps the cache")
    }

    @Test func theDebugSimulationStillComesFirst() async {
        store.entitlements = [FakeStoreClient.monthly()]
        await service.refresh()
        service.simulation = .free
        #expect(!service.canAccessGame(.runner))
        service.simulation = .real
        #expect(service.canAccessGame(.runner))
    }

    @Test func theLegalLinksAreConfigured() throws {
        let terms = try #require(StoreConfiguration.termsOfUseURL)
        #expect(terms.scheme == "https" && terms.host == "www.apple.com", "Apple's standard EULA")
        #expect(StoreConfiguration.hasPrivacyPolicy == (StoreConfiguration.privacyPolicyURL != nil))
    }

    @Test func productsComeFromTheStoreInPaywallOrder() async throws {
        let products = try await service.products()
        #expect(products.map(\.id) == StoreConfiguration.productIDs)
        #expect(products.first?.displayPrice == "$2.99")
    }

    @Test func currentTransactionJWSFollowsActiveVerifiedEntitlement() async {
        #expect(service.currentTransactionJWS() == nil)
        store.entitlements = [
            StoreEntitlement(
                productID: StoreConfiguration.monthlyProductID,
                transactionID: 42,
                isVerified: true,
                purchasedAt: FakeStoreClient.start,
                expiresAt: FakeStoreClient.start.addingTimeInterval(2 * 86_400),
                revokedAt: nil,
                isTrial: false,
                jwsRepresentation: "header.payload.sig"
            )
        ]
        await service.refresh()
        #expect(service.currentTransactionJWS() == "header.payload.sig")
    }
}

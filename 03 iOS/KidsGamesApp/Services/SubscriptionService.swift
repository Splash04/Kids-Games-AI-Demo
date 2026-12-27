//
//  SubscriptionService.swift
//  KidsGamesApp
//
//  Subscription and entitlement (KG-012): paid access comes only from verified StoreKit 2
//  transactions, re-checked at launch and on every transaction update, with the last verified one
//  cached in `SubscriptionInfo` for the grace rule in `EntitlementPolicy`. Find a Pair and Jumping the
//  Skies are free (PD-01); the other games need the subscription. Apple's introductory offer is the
//  only trial: the app grants no trial of its own. Contract: .okf/features/subscription.md.
//

import Foundation
import Observation
import SwiftData

@Observable
final class DefaultSubscriptionService {
    private let userService: DefaultUserService
    @ObservationIgnored private let store: StoreClient
    @ObservationIgnored private let cache: SubscriptionCache
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var refreshGeneration = 0
    /// What the App Store last said, or the grace it allows; paid access follows it.
    private(set) var entitlement: EntitlementState = .none
    /// Raw JWS of the currently active verified transaction, used only for server verification (KG-121).
    @ObservationIgnored private var currentVerifiedJWS: String?

    #if DEBUG
    // DEBUG only (KG-096): a developer's payment simulation from parent controls. Release builds
    // compile none of this, so their access comes only from the real path below.
    @ObservationIgnored private let simulationStore: PaymentSimulationStore
    var simulation: PaymentSimulation {
        didSet { simulationStore.save(simulation) }
    }

    init(
        userService: DefaultUserService, container: ModelContainer, store: StoreClient,
        now: @escaping () -> Date = { Date() }, simulationStore: PaymentSimulationStore = PaymentSimulationStore()
    ) {
        self.userService = userService
        self.store = store
        cache = SubscriptionCache(container: container)
        self.now = now
        self.simulationStore = simulationStore
        simulation = simulationStore.load()
    }

    /// The simulated access, unless the UI smoke run is driving the app with its own flags.
    private var simulatedAccess: Bool? {
        UITestingLaunch.current.isActive ? nil : simulation.forcedAccess
    }
    #else
    init(userService: DefaultUserService, container: ModelContainer, store: StoreClient, now: @escaping () -> Date = { Date() }) {
        self.userService = userService
        self.store = store
        cache = SubscriptionCache(container: container)
        self.now = now
    }
    #endif

    var isSubscriptionActive: Bool {
        #if DEBUG
        if let simulatedAccess { return simulatedAccess }
        #endif
        if UITestingLaunch.current.unlockAll { return true }
        return entitlement.grantsAccess
    }

    func canAccessGame(_ gameID: GameID) -> Bool {
        if GameCatalog.info(for: gameID).isFree { return true }
        return isSubscriptionActive
    }

    /// Returns the verified StoreKit 2 JWS for the active subscription, if available.
    func currentTransactionJWS() -> String? {
        guard isSubscriptionActive else { return nil }
        return currentVerifiedJWS
    }

    /// The plans, in the paywall's order, with the App Store's names, prices and trial eligibility.
    func products() async throws -> [StoreProduct] {
        try await store.products(for: StoreConfiguration.productIDs)
    }

    /// Buys `productID`. Only a verified purchase changes access; it is applied before this returns.
    func purchase(_ productID: String) async -> PurchaseOutcome {
        do {
            let outcome = try await store.purchase(productID) // conv:allow kids_purchase_behind_gate gated paywall only
            if outcome.changesAccess { await refresh() }
            return outcome
        } catch {
            return .failed(String(describing: error))
        }
    }

    /// Restore Purchases: the App Store syncs this Apple ID's transactions, then access is re-derived.
    func restore() async throws {
        try await store.sync()
        await refresh()
    }

    /// Re-derives access from the App Store's current entitlements.
    /// Overlapping refreshes may answer out of order; only the latest one's answer is applied, so an
    /// older answer (from before a refund, say) can never overwrite a newer one.
    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        let entitlements = await store.currentEntitlements()
        guard generation == refreshGeneration else { return }
        apply(entitlements)
    }

    /// Follows renewals, expiry, refunds and Ask to Buy approvals for the service's life.
    func startListening() {
        guard listener == nil else { return }
        let updates = store.updates()
        listener = Task { [weak self] in
            for await _ in updates {
                guard let self else { return }
                await self.refresh()
            }
        }
    }

    /// The listener ends with the service.
    isolated deinit {
        listener?.cancel()
    }

    private func apply(_ entitlements: [StoreEntitlement]) {
        let userID = userService.currentUser?.userID
        let cached = userID.flatMap { cache.load(userID: $0) }
        let state = EntitlementPolicy.access(
            entitlements: entitlements, cache: cached, productIDs: Set(StoreConfiguration.productIDs), now: now())
        entitlement = state
        let allowedProducts = Set(StoreConfiguration.productIDs)
        let currentTime = now()
        currentVerifiedJWS = entitlements
            .filter { item in
                item.isVerified
                    && item.revokedAt == nil
                    && allowedProducts.contains(item.productID)
                    && (item.expiresAt.map { $0 > currentTime } ?? true)
                    && item.jwsRepresentation != nil
            }
            .max { ($0.expiresAt ?? .distantFuture) < ($1.expiresAt ?? .distantFuture) }?
            .jwsRepresentation
        guard let userID else { return }
        switch state {
        case let .active(productID, expiresAt, isTrial):
            cache.store(CachedEntitlement(productID: productID, expiresAt: expiresAt, isTrial: isTrial, verifiedAt: now()),
                        userID: userID)
        case .grace:
            break
        case .none:
            cache.clear(userID: userID)
        }
        mirror(state.grantsAccess ? .active : .free)
    }

    /// `User.subscriptionStatus` mirrors access for older readers; it never grants anything itself.
    private func mirror(_ status: SubscriptionStatus) {
        guard let user = userService.currentUser, user.subscriptionStatus != status else { return }
        let previous = user.subscriptionStatus
        user.subscriptionStatus = status
        do {
            try userService.save()
        } catch {
            user.subscriptionStatus = previous
        }
    }
}

/// The last verified entitlement in `SubscriptionInfo`, written through its own context so a failed
/// save never touches other services' changes. A read failure counts as no cache, which can only ever
/// remove access, never grant it.
struct SubscriptionCache {
    private let context: ModelContext

    init(container: ModelContainer) {
        context = ModelContext(container)
    }

    func load(userID: UUID) -> CachedEntitlement? {
        guard let row = rows(userID: userID).max(by: { $0.lastVerifiedDate < $1.lastVerifiedDate }) else { return nil }
        return CachedEntitlement(
            productID: row.productID, expiresAt: row.expiryDate, isTrial: row.isTrialPeriod, verifiedAt: row.lastVerifiedDate)
    }

    func store(_ entitlement: CachedEntitlement, userID: UUID) {
        for row in rows(userID: userID) { context.delete(row) }
        let row = SubscriptionInfo(userID: userID, productID: entitlement.productID, isTrialPeriod: entitlement.isTrial)
        row.expiryDate = entitlement.expiresAt
        row.lastVerifiedDate = entitlement.verifiedAt
        context.insert(row)
        save()
    }

    func clear(userID: UUID) {
        let existing = rows(userID: userID)
        guard !existing.isEmpty else { return }
        for row in existing { context.delete(row) }
        save()
    }

    private func rows(userID: UUID) -> [SubscriptionInfo] {
        let descriptor = FetchDescriptor<SubscriptionInfo>(predicate: #Predicate { $0.userID == userID })
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Its own context, so a failed save is rolled back without touching anything else.
    private func save() {
        do {
            try context.save()
        } catch {
            context.rollback()
        }
    }
}

//
//  AppStoreClient.swift
//  KidsGamesApp
//
//  The live App Store (KG-012): StoreKit 2 behind `StoreClient`. Every decision about access lives in
//  `EntitlementPolicy` and `DefaultSubscriptionService`, which are unit-tested; this file only maps
//  StoreKit calls and types. It is excluded from diff coverage (`COVERAGE_EXCLUDE` in
//  scripts/agent/project.conf, maintainer decision 2026-11-29) because no test here can run StoreKit:
//  `StoreKitTest` does not build under warnings-as-errors and the command-line test run ignores a
//  scheme's StoreKit file. It is checked by hand in Xcode with `03 iOS/StoreKit/KidsGames.storekit`
//  (.okf/features/subscription.md, "Manual check before release").
//

import Foundation
import StoreKit

/// StoreKit 2. Verified transactions are finished as soon as they arrive.
final class AppStoreClient: StoreClient {
    private var loaded: [String: Product] = [:]

    func products(for ids: [String]) async throws -> [StoreProduct] {
        let products = try await Product.products(for: ids)
        var result: [StoreProduct] = []
        for product in products {
            loaded[product.id] = product
            let freeTrial = product.subscription?.introductoryOffer?.paymentMode == .freeTrial
            let eligible = await product.subscription?.isEligibleForIntroOffer ?? false
            result.append(StoreProduct(
                id: product.id, displayName: product.displayName, displayPrice: product.displayPrice,
                price: product.price, offersFreeTrial: freeTrial && eligible))
        }
        return result.sorted { (ids.firstIndex(of: $0.id) ?? 0) < (ids.firstIndex(of: $1.id) ?? 0) }
    }

    func purchase(_ productID: String) async throws -> PurchaseOutcome {
        let product: Product
        if let known = loaded[productID] {
            product = known
        } else if let fetched = try await Product.products(for: [productID]).first {
            product = fetched
        } else {
            return .failed("unknown product \(productID)")
        }
        switch try await product.purchase() { // conv:allow kids_purchase_behind_gate gated paywall only
        case let .success(.verified(transaction)):
            await transaction.finish()
            return .purchased(Self.entitlement(transaction, isVerified: true, jwsRepresentation: nil))
        case .success(.unverified):
            return .unverified
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .failed("unknown purchase result")
        }
    }

    func currentEntitlements() async -> [StoreEntitlement] {
        var result: [StoreEntitlement] = []
        for await verification in Transaction.currentEntitlements {
            result.append(Self.entitlement(verification))
        }
        return result
    }

    func updates() -> AsyncStream<StoreEntitlement> {
        AsyncStream { continuation in
            let task = Task {
                for await verification in Transaction.updates {
                    if case let .verified(transaction) = verification { await transaction.finish() }
                    continuation.yield(Self.entitlement(verification))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func sync() async throws {
        try await AppStore.sync()
    }

    private static func entitlement(_ verification: VerificationResult<Transaction>) -> StoreEntitlement {
        switch verification {
        case let .verified(transaction):
            entitlement(transaction, isVerified: true, jwsRepresentation: verification.jwsRepresentation)
        case let .unverified(transaction, _):
            entitlement(transaction, isVerified: false, jwsRepresentation: verification.jwsRepresentation)
        }
    }

    private static func entitlement(
        _ transaction: Transaction,
        isVerified: Bool,
        jwsRepresentation: String?
    ) -> StoreEntitlement {
        StoreEntitlement(
            productID: transaction.productID, transactionID: transaction.id, isVerified: isVerified,
            purchasedAt: transaction.purchaseDate, expiresAt: transaction.expirationDate,
            revokedAt: transaction.revocationDate, isTrial: transaction.offer?.paymentMode == .freeTrial,
            jwsRepresentation: jwsRepresentation)
    }
}

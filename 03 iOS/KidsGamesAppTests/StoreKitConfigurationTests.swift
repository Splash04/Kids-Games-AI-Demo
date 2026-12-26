//
//  StoreKitConfigurationTests.swift
//  KidsGamesAppTests
//
//  The local StoreKit configuration (KG-012): `03 iOS/StoreKit/KidsGames.storekit` defines one
//  family-shareable group with both plans at the PD-03 prices, each with Apple's 1-month free trial,
//  under the identifiers in `StoreConfiguration`. The Run scheme uses it, so the app buys from it in
//  Xcode; the command-line test run does not apply a scheme's StoreKit file, and `StoreKitTest` does
//  not build here (its headers use an API deprecated in iOS 18, and the project treats warnings as
//  errors), so purchases and refunds are covered with the fake store and the real client is checked
//  by hand (.okf/operations/app-store-payments.md).
//

import Foundation
@testable import KidsGamesApp
import Testing

@MainActor
struct StoreKitConfigurationTests {
    private static var file: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../StoreKit/KidsGames.storekit")
            .standardized
    }

    private func subscriptions() throws -> [[String: Any]] {
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: Self.file)) as? [String: Any])
        let groups = try #require(root["subscriptionGroups"] as? [[String: Any]])
        #expect(groups.count == 1, "one subscription group")
        #expect(groups.first?["name"] as? String == StoreConfiguration.subscriptionGroupName)
        return try #require(groups.first?["subscriptions"] as? [[String: Any]])
    }

    @Test func theFileDefinesBothPlansAsDecided() throws {
        let plans = try subscriptions()
        let byID = Dictionary(uniqueKeysWithValues: plans.compactMap { plan in (plan["productID"] as? String).map { ($0, plan) } })
        #expect(Set(byID.keys) == Set(StoreConfiguration.productIDs))
        let monthly = try #require(byID[StoreConfiguration.monthlyProductID])
        let yearly = try #require(byID[StoreConfiguration.yearlyProductID])
        #expect(monthly["displayPrice"] as? String == "2.99" && monthly["recurringSubscriptionPeriod"] as? String == "P1M")
        #expect(yearly["displayPrice"] as? String == "14.99" && yearly["recurringSubscriptionPeriod"] as? String == "P1Y")
        for plan in plans {
            let offer = try #require(plan["introductoryOffer"] as? [String: Any])
            #expect(offer["paymentMode"] as? String == "free" && offer["subscriptionPeriod"] as? String == "P1M")
            #expect(plan["familyShareable"] as? Bool == true)
        }
    }
}

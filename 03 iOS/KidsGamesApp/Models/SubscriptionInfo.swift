//
//  SubscriptionInfo.swift
//  KidsGamesApp
//
//  Local cache of App Store subscription state — see .okf/architecture/data-schema.md.
//

import Foundation
import SwiftData

extension SchemaV10 {
    @Model
    final class SubscriptionInfo {
        @Attribute(.unique) var subInfoID: UUID
        var userID: UUID
        /// App Store product identifier, e.g. "com.example.kidsgames.monthly".
        var productID: String
        var purchaseDate: Date
        var expiryDate: Date?
        var isTrialPeriod: Bool
        var isAutoRenewal: Bool
        var lastVerifiedDate: Date
        var receiptData: String?

        init(userID: UUID, productID: String, isTrialPeriod: Bool, isAutoRenewal: Bool = true) {
            self.subInfoID = UUID()
            self.userID = userID
            self.productID = productID
            self.purchaseDate = .now
            self.isTrialPeriod = isTrialPeriod
            self.isAutoRenewal = isAutoRenewal
            self.lastVerifiedDate = .now
        }
    }
}

typealias SubscriptionInfo = SchemaV10.SubscriptionInfo

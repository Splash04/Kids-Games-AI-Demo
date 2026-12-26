//
//  StoreConfiguration.swift
//  KidsGamesApp
//
//  The App Store products the app sells (KG-012, PD-03): one auto-renewable subscription group,
//  "Premium", with a monthly and a yearly plan, each with Apple's 1-month free trial as the
//  introductory offer. Prices, trial and names live in App Store Connect (and, for the simulator, in
//  `03 iOS/StoreKit/KidsGames.storekit`); the app only knows these identifiers.
//
//  TODO(app-store): create the group and both products in App Store Connect with exactly these
//  identifiers — step by step in .okf/operations/app-store-payments.md. The identifiers are not tied
//  to the bundle ID, so registering the real bundle ID needs no change here.
//

import Foundation

nonisolated enum StoreConfiguration {
    static let monthlyProductID = "kidsgames.premium.monthly"
    static let yearlyProductID = "kidsgames.premium.yearly"
    /// The subscription group's reference name in App Store Connect.
    static let subscriptionGroupName = "Premium"

    /// The order the paywall lists them in.
    static let productIDs = [monthlyProductID, yearlyProductID]

    /// Apple's standard Terms of Use (EULA); App Store Connect uses it unless a custom EULA is set.
    static let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    /// TODO(app-store): the published privacy policy page. App Review rejects a subscription without a
    /// privacy policy link in the app; while this is nil the paywall hides the link.
    static let privacyPolicyURL: URL? = nil

    static var hasPrivacyPolicy: Bool { privacyPolicyURL != nil }

    /// Whether `productID` is one of this app's plans; other apps' transactions never grant access.
    static func sells(_ productID: String) -> Bool {
        productIDs.contains(productID)
    }
}

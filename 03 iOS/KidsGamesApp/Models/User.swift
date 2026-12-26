//
//  User.swift
//  KidsGamesApp
//
//  Parent/child account entity — see .okf/architecture/data-schema.md.
//  The parental PIN is deliberately NOT stored here; it lives in the iOS
//  Keychain (see PINStore.swift).
//

import Foundation
import SwiftData

enum SubscriptionStatus: String, Codable {
    case active
    case trial
    case expired
    case free
}

extension SchemaV10 {
    @Model
    final class User {
        @Attribute(.unique) var userID: UUID
        var parentName: String
        var parentEmail: String?
        var accountCreatedDate: Date
        var lastSyncDate: Date?
        var iCloudID: String?
        var subscriptionStatusRaw: String
        var subscriptionStartDate: Date?
        var trialEndDate: Date?
        var languageCode: String
        var soundEffectsEnabled: Bool = false
        var hapticsEnabled: Bool = false
        // Sensory channels added in SchemaV2 (KG-025); the declared defaults fill migrated rows.
        var voiceEnabled: Bool = true
        var musicEnabled: Bool = false
        var sensorySetupCompleted: Bool = false
        // The parent-chosen companion name (KG-089), added in SchemaV4; never stored in CompanionState.
        var companionName: String = ""
        var companionNameChosen: Bool = false
        // The parent's choice to open on the games instead of the yard (SchemaV6, KG-095); on by default.
        var yardHomeEnabled: Bool = true
        // The parent's microphone setting (SchemaV7, KG-070); off until a parent turns it on.
        var microphoneEnabled: Bool = false
        // Opt-in anonymous weekly binned parent insights (SchemaV9, KG-122); off by default.
        var parentInsightsEnabled: Bool = false
        var dataVersion: Int

        var subscriptionStatus: SubscriptionStatus {
            get { SubscriptionStatus(rawValue: subscriptionStatusRaw) ?? .free }
            set { subscriptionStatusRaw = newValue.rawValue }
        }

        init(
            userID: UUID = UUID(),
            parentName: String = "",
            parentEmail: String? = nil,
            subscriptionStatus: SubscriptionStatus = .free,
            languageCode: String = "en",
            dataVersion: Int = 1
        ) {
            self.userID = userID
            self.parentName = parentName
            self.parentEmail = parentEmail
            self.accountCreatedDate = .now
            self.subscriptionStatusRaw = subscriptionStatus.rawValue
            self.languageCode = languageCode
            self.soundEffectsEnabled = false
            self.hapticsEnabled = false
            self.voiceEnabled = true
            self.musicEnabled = false
            self.sensorySetupCompleted = false
            self.companionName = ""
            self.companionNameChosen = false
            self.dataVersion = dataVersion
        }
    }
}

typealias User = SchemaV10.User

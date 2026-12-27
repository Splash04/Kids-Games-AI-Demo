//
//  SchemaV8.swift
//  KidsGamesApp
//
//  Frozen copy of SchemaV8 (version 8.0.0) so migrations can always open a V8 store
//  even as the live models move on. Never edit this file — add a new VersionedSchema
//  version in KidsGamesSchema.swift instead (see .okf/architecture/data-schema.md).
//

import Foundation
import SwiftData

extension SchemaV8 {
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

    @Model
    final class GameProgress {
        #Index<GameProgress>([\.userID, \.gameID])

        @Attribute(.unique) var progressID: UUID
        var userID: UUID
        var gameID: String
        var currentLevel: Int
        var totalScore: Int
        var totalPlayTime: TimeInterval
        var sessionsPlayed: Int
        var lastPlayedDate: Date
        var isCompleted: Bool
        /// Game-specific state, serialized JSON (kept opaque at this layer).
        var customData: Data?
        /// Sync conflict resolution: last-write-wins on this timestamp.
        var lastUpdatedDate: Date
        var syncedToCloud: Bool

        init(userID: UUID, gameID: String, currentLevel: Int = 1) {
            self.progressID = UUID()
            self.userID = userID
            self.gameID = gameID
            self.currentLevel = currentLevel
            self.totalScore = 0
            self.totalPlayTime = 0
            self.sessionsPlayed = 0
            self.lastPlayedDate = .now
            self.isCompleted = false
            self.lastUpdatedDate = .now
            self.syncedToCloud = false
        }
    }

    @Model
    final class TimeLimitSettings {
        @Attribute(.unique) var settingID: UUID
        var userID: UUID
        var gameID: String
        /// Daily limit in minutes. `nil` means unlimited.
        var dailyLimitMinutes: Int?
        var isEnabled: Bool
        /// Minutes remaining at which a gentle warning is shown.
        var warningThreshold: Int?
        var lastUpdatedDate: Date

        init(
            userID: UUID,
            gameID: String,
            dailyLimitMinutes: Int? = nil,
            isEnabled: Bool = true,
            warningThreshold: Int? = 5
        ) {
            self.settingID = UUID()
            self.userID = userID
            self.gameID = gameID
            self.dailyLimitMinutes = dailyLimitMinutes
            self.isEnabled = isEnabled
            self.warningThreshold = warningThreshold
            self.lastUpdatedDate = .now
        }
    }

    @Model
    final class DailyUsage {
        #Index<DailyUsage>([\.userID, \.usageDate])

        @Attribute(.unique) var usageID: UUID
        var userID: UUID
        var gameID: String
        /// Normalized to start-of-day so (userID, gameID, usageDate) is unique per day.
        var usageDate: Date
        var secondsPlayed: Int
        var sessionCount: Int
        var totalScore: Int?

        var minutesPlayed: Int { secondsPlayed / 60 }

        init(userID: UUID, gameID: String, usageDate: Date) {
            self.usageID = UUID()
            self.userID = userID
            self.gameID = gameID
            self.usageDate = usageDate
            self.secondsPlayed = 0
            self.sessionCount = 0
        }
    }

    @Model
    final class AnalyticsEvent {
        #Index<AnalyticsEvent>([\.sentToAnalytics, \.timestamp])

        @Attribute(.unique) var eventID: UUID
        var userID: UUID
        var gameID: String
        var eventType: String
        var timestamp: Date
        /// Event-specific data, serialized JSON dictionary [String: String].
        var metadata: Data?
        var sentToAnalytics: Bool

        init(userID: UUID, gameID: String, eventType: String, metadata: Data? = nil) {
            self.eventID = UUID()
            self.userID = userID
            self.gameID = gameID
            self.eventType = eventType
            self.timestamp = .now
            self.metadata = metadata
            self.sentToAnalytics = false
        }
    }

    @Model
    final class ParentFeedback {
        @Attribute(.unique) var feedbackID: UUID
        var userID: UUID
        /// "bug_report", "feature_request", "general"
        var feedbackType: String
        var title: String
        var message: String
        var attachmentData: Data?
        var timestamp: Date
        var deviceInfo: String?
        var sentToServer: Bool

        init(userID: UUID, feedbackType: String, title: String, message: String, deviceInfo: String? = nil) {
            self.feedbackID = UUID()
            self.userID = userID
            self.feedbackType = feedbackType
            self.title = title
            self.message = message
            self.timestamp = .now
            self.deviceInfo = deviceInfo
            self.sentToServer = false
        }
    }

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

    @Model
    final class CompanionState {
        @Attribute(.unique) var userID: UUID = UUID()
        var energy: Double = 1
        var fullness: Double = 1
        var fun: Double = 1
        var closeness: Double = 1
        var needsUpdatedAt: Date = Date.now
        var lastSessionDate: Date?
        /// Decayed favourite counts, JSON.
        var favouritesData: Data = Data()
        /// The activity bandit, JSON.
        var banditData: Data = Data()
        /// The decision log as JSON Lines, exactly the bytes of the parent export. Can reach a few MB.
        @Attribute(.externalStorage) var decisionLogData: Data = Data()
        var dataVersion: Int = 1

        init(userID: UUID, needsUpdatedAt: Date = .now) {
            self.userID = userID
            self.needsUpdatedAt = needsUpdatedAt
        }
    }

    @Model
    final class WordProgress {
        #Unique<WordProgress>([\.userID, \.wordID, \.languageCode])
        #Index<WordProgress>([\.userID, \.languageCode])

        var userID: UUID = UUID()
        /// The lexicon's stable word key (`dog`).
        var wordID: String = ""
        var languageCode: String = "ru"
        var receptiveStage: Int = 0
        var expressiveStage: Int = 0
        var promptLevel: Int = 3
        /// The evidence counters and per-track due dates, JSON.
        var evidenceData: Data = Data()
        var lastSeen: Date?
        /// The earliest due date of either track.
        var nextDue: Date?
        var dataVersion: Int = 1

        init(userID: UUID, wordID: String, languageCode: String) {
            self.userID = userID
            self.wordID = wordID
            self.languageCode = languageCode
        }
    }

    @Model
    final class InstalledContentPack {
        #Unique<InstalledContentPack>([\.packID])

        var packID: String = ""
        var gameID: String = "find_a_pair"
        var version: Int = 1
        var tier: String = "free"
        var sizeBytes: Int = 0
        /// Localized title dictionary `[String: String]` encoded as JSON.
        var titleJSON: Data = Data()
        /// Verified asset entries (`[InstalledPackAssetRecord]`) encoded as JSON.
        var manifestJSON: Data = Data()
        var isEnabled: Bool = true
        var installedAt: Date = Date.now

        init(
            packID: String,
            gameID: String = "find_a_pair",
            version: Int,
            tier: String,
            sizeBytes: Int,
            titleJSON: Data,
            manifestJSON: Data,
            isEnabled: Bool = true,
            installedAt: Date = .now
        ) {
            self.packID = packID
            self.gameID = gameID
            self.version = version
            self.tier = tier
            self.sizeBytes = sizeBytes
            self.titleJSON = titleJSON
            self.manifestJSON = manifestJSON
            self.isEnabled = isEnabled
            self.installedAt = installedAt
        }
    }
}

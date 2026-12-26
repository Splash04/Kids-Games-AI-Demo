//
//  TimeLimitSettings.swift
//  KidsGamesApp
//
//  Parental daily time limit per game — see .okf/architecture/data-schema.md.
//

import Foundation
import SwiftData

extension SchemaV10 {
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
}

typealias TimeLimitSettings = SchemaV10.TimeLimitSettings

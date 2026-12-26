//
//  DailyUsage.swift
//  KidsGamesApp
//
//  Daily usage log per game, for parental reporting — see .okf/architecture/data-schema.md.
//  Stored at second granularity so many short sessions aren't rounded away;
//  `minutesPlayed` is the reporting view over it.
//

import Foundation
import SwiftData

extension SchemaV10 {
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
}

typealias DailyUsage = SchemaV10.DailyUsage

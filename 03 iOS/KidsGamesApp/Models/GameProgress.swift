//
//  GameProgress.swift
//  KidsGamesApp
//
//  Per-game progress record — see .okf/architecture/data-schema.md.
//

import Foundation
import SwiftData

extension SchemaV10 {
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
}

typealias GameProgress = SchemaV10.GameProgress

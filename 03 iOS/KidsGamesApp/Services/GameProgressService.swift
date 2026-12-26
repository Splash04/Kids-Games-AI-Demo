//
//  GameProgressService.swift
//  KidsGamesApp
//
//  Save/load game state — see .okf/architecture/service-contracts.md.
//  Saves to SwiftData immediately (offline-first); CloudKit sync is queued
//  behind LocalOnlyCloudKitService until the capability is configured.
//

import Foundation
import Observation
import SwiftData

@Observable
final class DefaultGameProgressService {
    private let modelContext: ModelContext
    private let userService: DefaultUserService

    init(modelContext: ModelContext, userService: DefaultUserService) {
        self.modelContext = modelContext
        self.userService = userService
    }

    /// Fetches the progress record for a game, creating it on first play.
    func progress(for gameID: GameID) -> GameProgress {
        let userID = userService.currentUser?.userID ?? UUID()
        let raw = gameID.rawValue
        let descriptor = FetchDescriptor<GameProgress>(
            predicate: #Predicate { $0.userID == userID && $0.gameID == raw }
        )
        if let existing = try? modelContext.fetch(descriptor).first {
            return existing
        }
        let fresh = GameProgress(userID: userID, gameID: raw)
        modelContext.insert(fresh)
        try? modelContext.save()
        return fresh
    }

    func setLevel(_ level: Int, for gameID: GameID) {
        let record = progress(for: gameID)
        record.currentLevel = level
        record.lastPlayedDate = .now
        record.lastUpdatedDate = .now
        record.syncedToCloud = false
        try? modelContext.save()
    }

    /// Called when a game session ends (back to menu / app background).
    func recordSession(_ gameID: GameID, duration: TimeInterval) {
        let record = progress(for: gameID)
        record.totalPlayTime += duration
        record.sessionsPlayed += 1
        record.lastPlayedDate = .now
        record.lastUpdatedDate = .now
        record.syncedToCloud = false
        try? modelContext.save()
    }

    func addScore(_ points: Int, for gameID: GameID) {
        let record = progress(for: gameID)
        record.totalScore += points
        record.lastUpdatedDate = .now
        try? modelContext.save()
    }

    func setCustomData(_ data: Data?, for gameID: GameID) {
        let record = progress(for: gameID)
        record.customData = data
        record.lastUpdatedDate = .now
        record.syncedToCloud = false
        try? modelContext.save()
    }
}

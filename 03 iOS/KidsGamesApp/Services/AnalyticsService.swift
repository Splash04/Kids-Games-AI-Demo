//
//  AnalyticsService.swift
//  KidsGamesApp
//
//  Usage tracking — see .okf/architecture/service-contracts.md.
//  Events are cached in SwiftData; a future uploader batches rows where
//  `sentToAnalytics == false` to Firebase/Amplitude (decision pending).
//

import Foundation
import Observation
import SwiftData

@Observable
final class DefaultAnalyticsService {
    private let modelContext: ModelContext
    private let userService: DefaultUserService

    init(modelContext: ModelContext, userService: DefaultUserService) {
        self.modelContext = modelContext
        self.userService = userService
    }

    func logGameStart(_ gameID: GameID) {
        logEvent(type: "game_start", gameID: gameID.rawValue)
    }

    func logGameEnd(_ gameID: GameID, duration: TimeInterval) {
        logEvent(type: "game_end", gameID: gameID.rawValue, metadata: ["duration": String(Int(duration))])
    }

    func logLevelComplete(_ gameID: GameID, level: Int) {
        logEvent(type: "level_complete", gameID: gameID.rawValue, metadata: ["level": String(level)])
    }

    func logEvent(type: String, gameID: String?, metadata: [String: String] = [:]) {
        guard let userID = userService.currentUser?.userID else { return }
        let data = metadata.isEmpty ? nil : try? JSONEncoder().encode(metadata)
        let event = AnalyticsEvent(userID: userID, gameID: gameID ?? "app", eventType: type, metadata: data)
        modelContext.insert(event)
        try? modelContext.save()
    }
}

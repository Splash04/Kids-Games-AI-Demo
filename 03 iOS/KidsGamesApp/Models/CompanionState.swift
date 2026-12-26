//
//  CompanionState.swift
//  KidsGamesApp
//
//  The companion's persisted needs, memory, bandit and decision log (KG-081) — see
//  .okf/architecture/data-schema.md. Plain values and JSON blobs only: Models sits below the speech
//  module, so the mapping to the companion's own types lives in `Modules/SpeechCore/Companion`.
//  Anonymous by construction: no name, free text or audio.
//

import Foundation
import SwiftData

extension SchemaV10 {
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
}

typealias CompanionState = SchemaV10.CompanionState

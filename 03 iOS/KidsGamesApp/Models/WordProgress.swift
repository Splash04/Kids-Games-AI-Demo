//
//  WordProgress.swift
//  KidsGamesApp
//
//  One word's progress for one child and language (KG-050) — see .okf/architecture/data-schema.md.
//  Plain values and one JSON blob only: Models sits below the speech module, so the mapping to the
//  engine's `WordState` lives in `Modules/SpeechCore/Progress`. Anonymous by construction: ids,
//  counters and dates, no audio or free text.
//

import Foundation
import SwiftData

extension SchemaV10 {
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
}

typealias WordProgress = SchemaV10.WordProgress

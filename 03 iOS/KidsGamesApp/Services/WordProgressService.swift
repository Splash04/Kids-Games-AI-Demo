//
//  WordProgressService.swift
//  KidsGamesApp
//
//  Store I/O for the speech engine's per-word progress (KG-050): read a language's rows and write a
//  batch once. Works with plain values only; the mapping to the engine's `WordState` is in
//  `Modules/SpeechCore/Progress`, so Services never import the speech module.
//

import Foundation
import Observation
import SwiftData

@Observable
final class WordProgressService {
    private let modelContext: ModelContext
    private let userService: DefaultUserService

    /// Saves the context; tests inject a failing one to reach the failure path.
    private let persist: (ModelContext) throws -> Void
    /// Runs before every read; tests inject a throwing one to reach "could not look".
    private let beforeRead: () throws -> Void

    init(
        modelContext: ModelContext,
        userService: DefaultUserService,
        persist: @escaping (ModelContext) throws -> Void = { try $0.save() },
        beforeRead: @escaping () throws -> Void = {}
    ) {
        // Its own context on the same store: a rollback after a failed save discards only this
        // service's pending changes, never another service's.
        self.modelContext = ModelContext(modelContext.container)
        self.userService = userService
        self.persist = persist
        self.beforeRead = beforeRead
    }

    /// Whether a user is restored: without one, an empty read means "could not look", not "nothing saved".
    var hasUser: Bool { userService.currentUser != nil }

    /// The current user's rows for a language; throws when the store cannot be read, so a caller can
    /// tell "nothing saved yet" from "could not look".
    func rows(languageCode: String) throws -> [WordProgress] {
        guard let userID = userService.currentUser?.userID else { return [] }
        return try fetch(userID: userID, languageCode: languageCode)
    }

    /// Creates the missing rows for `wordIDs`, applies `update` to each and saves once. Returns false,
    /// with nothing changed, when there is no user, the rows cannot be read, `update` throws or the
    /// save fails, so the caller keeps its state in memory and can save again later.
    @discardableResult
    func write(
        languageCode: String, wordIDs: [String], _ update: (String, WordProgress) throws -> Void
    ) -> Bool {
        guard let userID = userService.currentUser?.userID else { return false }
        do {
            var existing = Dictionary(
                try fetch(userID: userID, languageCode: languageCode).map { ($0.wordID, $0) },
                uniquingKeysWith: { first, _ in first })
            for wordID in wordIDs {
                let row = existing[wordID] ?? insertFresh(userID: userID, wordID: wordID, languageCode: languageCode)
                existing[wordID] = row
                try update(wordID, row)
            }
            try persist(modelContext)
            return true
        } catch {
            modelContext.rollback()
            return false
        }
    }

    private func fetch(userID: UUID, languageCode: String) throws -> [WordProgress] {
        try beforeRead()
        let descriptor = FetchDescriptor<WordProgress>(
            predicate: #Predicate { $0.userID == userID && $0.languageCode == languageCode })
        return try modelContext.fetch(descriptor)
    }

    private func insertFresh(userID: UUID, wordID: String, languageCode: String) -> WordProgress {
        let fresh = WordProgress(userID: userID, wordID: wordID, languageCode: languageCode)
        modelContext.insert(fresh)
        return fresh
    }
}

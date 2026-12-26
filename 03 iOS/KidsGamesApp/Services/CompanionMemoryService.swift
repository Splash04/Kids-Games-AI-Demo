//
//  CompanionMemoryService.swift
//  KidsGamesApp
//
//  Store I/O for the companion's persisted state (KG-081): read, write once, reset and the export
//  bytes. Works with plain values only; the mapping to the companion's types is in
//  `Modules/SpeechCore/Companion`, so Services never import the speech module.
//

import Foundation
import Observation
import SwiftData

@Observable
final class CompanionMemoryService {
    private let modelContext: ModelContext
    private let userService: DefaultUserService

    /// Rises with every reset, so a session holding older state knows not to write it back.
    private(set) var resetGeneration = 0

    /// Saves the context; tests inject a failing one to reach the reset's failure path.
    private let persist: (ModelContext) throws -> Void

    init(
        modelContext: ModelContext,
        userService: DefaultUserService,
        persist: @escaping (ModelContext) throws -> Void = { try $0.save() }
    ) {
        // Its own context on the same store: a rollback after a failed save discards only the
        // companion's pending changes, never another service's.
        self.modelContext = ModelContext(modelContext.container)
        self.userService = userService
        self.persist = persist
    }

    /// The current user's row, if the companion has saved anything; nil also when it cannot be read.
    func state() -> CompanionState? {
        try? fetchState()
    }

    /// The current user's row; throws when the store cannot be read, so a caller can tell "nothing
    /// saved yet" from "could not look".
    func storedState() throws -> CompanionState? {
        try fetchState()
    }

    /// Creates the row when absent, applies `update` and saves once. Returns false, with nothing
    /// changed, when the row cannot be read, `update` throws or the save fails, so the caller keeps
    /// its state in memory and can save again later.
    @discardableResult
    func write(_ update: (CompanionState) throws -> Void) -> Bool {
        guard let userID = userService.currentUser?.userID else { return false }
        do {
            let record = try fetchState() ?? insertFresh(for: userID)
            try update(record)
            try persist(modelContext)
            return true
        } catch {
            modelContext.rollback()
            return false
        }
    }

    /// Forgets everything the companion learnt: deletes the row and bumps `resetGeneration`. Returns
    /// false, with the row and the generation untouched, when the row cannot be read or the deletion
    /// cannot be saved: a reset that looked done but came back on relaunch would mislead the parent.
    @discardableResult
    func reset() -> Bool {
        do {
            if let record = try fetchState() {
                modelContext.delete(record)
                try persist(modelContext)
            }
        } catch {
            modelContext.rollback()
            return false
        }
        resetGeneration += 1
        return true
    }

    /// The stored decision log (JSON Lines) for the parent export; nil when there is none.
    func exportedLog() -> Data? {
        guard let data = state()?.decisionLogData, !data.isEmpty else { return nil }
        return data
    }

    var hasMemory: Bool { state() != nil }

    private func fetchState() throws -> CompanionState? {
        guard let userID = userService.currentUser?.userID else { return nil }
        let descriptor = FetchDescriptor<CompanionState>(predicate: #Predicate { $0.userID == userID })
        return try modelContext.fetch(descriptor).first
    }

    private func insertFresh(for userID: UUID) -> CompanionState {
        let fresh = CompanionState(userID: userID)
        modelContext.insert(fresh)
        return fresh
    }
}

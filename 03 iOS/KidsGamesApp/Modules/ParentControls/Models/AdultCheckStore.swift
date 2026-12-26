//
//  AdultCheckStore.swift
//  KidsGamesApp
//
//  Keeps the adult check's wrong answers and current wait across sheet closes and launches (KG-094),
//  so closing the sheet never skips a wait. Kept next to the PIN in the Keychain: the app declares no
//  required-reason API, and a reinstall does not clear a wait either.
//

import Foundation

struct AdultCheckStore {
    private struct Saved: Codable {
        var failures: Int
        var waitUntil: Date?
    }

    /// What could not be written, by key: kept for the rest of the launch, so a failed write never
    /// lets closing and reopening the check skip a wait (KG-094).
    private static var unsaved: [String: Saved] = [:]

    let key: String
    private let lookup: @MainActor (String) -> KeychainLookup
    private let write: @MainActor (Data, String) -> Bool

    /// `lookup` and `write` reach the Keychain; tests replace them to simulate failures.
    init(
        key: String = "parent-adult-check",
        lookup: @escaping @MainActor (String) -> KeychainLookup = { KeychainHelper.lookup(key: $0) },
        write: @escaping @MainActor (Data, String) -> Bool = { KeychainHelper.save($0, key: $1) }
    ) {
        self.key = key
        self.lookup = lookup
        self.write = write
    }

    /// A fresh check at the first step that keeps any saved wrong answers and wait. Anything but a
    /// clean read fails closed with the longest wait from `now`, so a read error or damage never
    /// skips a wait: damaged data is overwritten, so that wait ends like any other; a read error
    /// keeps waiting until the Keychain answers again. A state that could not be written wins.
    func load(at now: Date = Date()) -> AdultCheckProgress {
        if let pending = Self.unsaved[key] { return Self.progress(from: pending) }
        switch lookup(key) {
        case .missing:
            return AdultCheckProgress()
        case .failed:
            return Self.closed(at: now)
        case let .found(data):
            guard let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
                let progress = Self.closed(at: now)
                save(progress)
                return progress
            }
            return Self.progress(from: saved)
        }
    }

    private static func progress(from saved: Saved) -> AdultCheckProgress {
        var progress = AdultCheckProgress()
        progress.failures = max(saved.failures, 0)
        progress.waitUntil = saved.waitUntil
        return progress
    }

    private static func closed(at now: Date) -> AdultCheckProgress {
        var progress = AdultCheckProgress()
        progress.failures = AdultCheck.waits.count
        progress.waitUntil = now.addingTimeInterval(AdultCheck.wait(afterFailures: progress.failures))
        return progress
    }

    func save(_ progress: AdultCheckProgress) {
        let saved = Saved(failures: progress.failures, waitUntil: progress.waitUntil)
        if let data = try? JSONEncoder().encode(saved), write(data, key) {
            Self.unsaved[key] = nil
        } else {
            Self.unsaved[key] = saved
        }
    }

    /// After a pass nothing is remembered.
    func clear() {
        Self.unsaved[key] = nil
        KeychainHelper.delete(key: key)
    }
}

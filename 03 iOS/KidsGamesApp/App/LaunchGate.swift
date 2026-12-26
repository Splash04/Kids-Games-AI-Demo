//
//  LaunchGate.swift
//  KidsGamesApp
//
//  What the app shows first (KG-089): a plain backdrop while the store loads, the name picker until the
//  parent has named the dog, then the home screen.
//

import Foundation

nonisolated enum LaunchGate: Equatable {
    case loading
    case needsName
    case ready

    /// A failed restore leaves no user and goes straight to `ready`: the child is never blocked.
    static func state(restored: Bool, hasUser: Bool, nameChosen: Bool) -> LaunchGate {
        guard restored else { return .loading }
        return hasUser && !nameChosen ? .needsName : .ready
    }
}

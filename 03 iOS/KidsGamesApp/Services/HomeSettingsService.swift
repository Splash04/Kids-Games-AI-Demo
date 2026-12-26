//
//  HomeSettingsService.swift
//  KidsGamesApp
//
//  The parent's choice to open the app on the games instead of the pet yard (KG-095, PD-15). It lives
//  on `User` (`yardHomeEnabled`, on by default); `HomeScreen.resolved(yardEnabled:)` turns it into the
//  home screen under the compile-time rollback switch.
//

import Foundation
import Observation

@MainActor
@Observable
final class HomeSettingsService {
    private let userService: DefaultUserService
    @ObservationIgnored private let save: @MainActor () throws -> Void

    /// `save` writes the store; tests replace it to simulate a failed save.
    init(userService: DefaultUserService, save: (@MainActor () throws -> Void)? = nil) {
        self.userService = userService
        self.save = save ?? { try userService.save() }
    }

    /// Whether the app opens on the yard; true until a parent turns it off, and with no user yet.
    var yardEnabled: Bool {
        userService.currentUser?.yardHomeEnabled ?? true
    }

    /// Stores the choice. False when there is no user yet or the save fails; a failed save puts back
    /// only this field (never a shared-context rollback).
    @discardableResult
    func setYardEnabled(_ enabled: Bool) -> Bool {
        guard let user = userService.currentUser else { return false }
        let previous = user.yardHomeEnabled
        user.yardHomeEnabled = enabled
        do {
            try save()
            return true
        } catch {
            user.yardHomeEnabled = previous
            return false
        }
    }
}

//
//  CompanionNameService.swift
//  KidsGamesApp
//
//  The parent-chosen name of the companion dog (KG-089). It lives on `User`, never in
//  `CompanionState`, so the parent's memory reset keeps it and the export never carries it.
//

import Foundation
import Observation

@MainActor
@Observable
final class CompanionNameService {
    private let userService: DefaultUserService

    init(userService: DefaultUserService) {
        self.userService = userService
    }

    /// The chosen name, empty until the parent picks one.
    var name: String {
        userService.currentUser?.companionName ?? ""
    }

    /// Whether the parent has answered the first-launch picker.
    var isChosen: Bool {
        userService.currentUser?.companionNameChosen ?? false
    }

    /// Validates and stores `raw`. False when it is invalid, there is no user yet or the save fails.
    @discardableResult
    func choose(_ raw: String) -> Bool {
        guard let name = CompanionName.normalized(raw), let user = userService.currentUser else { return false }
        let previous = (name: user.companionName, chosen: user.companionNameChosen)
        user.companionName = name
        user.companionNameChosen = true
        do {
            try userService.save()
            return true
        } catch {
            // Put back only these two fields (never a shared-context rollback): the picker stays up.
            user.companionName = previous.name
            user.companionNameChosen = previous.chosen
            return false
        }
    }
}

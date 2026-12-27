// DEMO: simplified. The production version also registers additional game modules and custom vector icons.
//
//  GameInfo.swift
//  KidsGamesApp
//

import SwiftUI

enum GameID: String, CaseIterable, Identifiable, Hashable {
    case findAPair = "find_a_pair"

    var id: String { rawValue }
}

enum GameIcon: Hashable, Sendable {
    case system(String)
}

struct GameInfo: Identifiable {
    let id: GameID
    let nameKey: LocalizedStringKey
    let icon: GameIcon
    let tint: Color
    let isFree: Bool
}

enum GameCatalog {
    static let all: [GameInfo] = [
        GameInfo(id: .findAPair, nameKey: "game.findapair.name", icon: .system("rectangle.on.rectangle.angled"), tint: .kgPrimary, isFree: true)
    ]

    static func info(for id: GameID) -> GameInfo {
        all.first { $0.id == id } ?? all[0]
    }
}

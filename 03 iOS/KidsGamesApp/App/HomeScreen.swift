// DEMO: simplified. The production version also routes to the companion yard home screen.
//
//  HomeScreen.swift
//  KidsGamesApp
//

enum HomeScreen {
    case gameMenu

    static let current: HomeScreen = .gameMenu

    static func resolved(yardEnabled: Bool) -> HomeScreen {
        .gameMenu
    }
}

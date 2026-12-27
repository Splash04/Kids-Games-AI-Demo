// DEMO: simplified. The production version also defines colour worlds for all games.
//
//  KGWorld.swift
//  KidsGamesApp
//

import SwiftUI

struct KGWorld: Equatable, Sendable {
    let primary: KGHue
    let secondary: KGHue

    static let sky = KGWorld(primary: .sky, secondary: .sun)
    static let meadow = KGWorld(primary: .mint, secondary: .sun)
    static let ocean = KGWorld(primary: .aqua, secondary: .sky)
    static let sunset = KGWorld(primary: .apricot, secondary: .pink)
    static let berry = KGWorld(primary: .berry, secondary: .pink)
    static let candy = KGWorld(primary: .pink, secondary: .berry)

    static let all: [KGWorld] = [.sky, .meadow, .ocean, .sunset, .berry, .candy]
}

extension EnvironmentValues {
    @Entry var kgWorld = KGWorld.sky
}

extension GameID {
    var world: KGWorld {
        switch self {
        case .findAPair: .candy
        }
    }
}

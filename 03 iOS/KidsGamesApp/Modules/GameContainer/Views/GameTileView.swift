//
//  GameTileView.swift
//  KidsGamesApp
//
//  Reusable game tile (Feature 1): a play-style KGGameCard sized to the grid's tile height, lip
//  included; icon + short label, lock for subscription-gated games.
//

import SwiftUI

struct GameTileView: View {
    let game: GameInfo
    let isLocked: Bool
    var height: CGFloat = 150
    var iconSize: CGFloat = 52
    var isCompact = false
    let action: () -> Void

    var body: some View {
        KGGameCard(title: game.nameKey, world: game.id.world, isLocked: isLocked, isCompact: isCompact, action: action) {
            GameIconView(icon: game.icon, tint: game.id.world.primary.deep, size: iconSize)
        }
        // Outside the card, so the height includes the chunky surface's lip.
        .frame(height: height)
        .accessibilityIdentifier("menu.tile.\(game.id.rawValue)")
    }
}

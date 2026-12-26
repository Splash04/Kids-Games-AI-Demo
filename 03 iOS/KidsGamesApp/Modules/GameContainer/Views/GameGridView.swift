//
//  GameGridView.swift
//  KidsGamesApp
//
//  Game grid per .okf/features/index.md: LazyVGrid whose column count and tile
//  height come from a GameGridLayout, so all tiles fit in both orientations.
//

import SwiftUI

struct GameGridView: View {
    let games: [GameInfo]
    let layout: GameGridLayout
    let isLocked: (GameID) -> Bool
    let onTap: (GameID) -> Void

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: GameGridLayout.spacing),
            count: layout.columns
        )
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: GameGridLayout.spacing) {
            ForEach(games) { game in
                GameTileView(
                    game: game,
                    isLocked: isLocked(game.id),
                    height: layout.tileSize.height,
                    iconSize: layout.iconSize,
                    isCompact: layout.isCompact
                ) {
                    onTap(game.id)
                }
            }
        }
    }
}

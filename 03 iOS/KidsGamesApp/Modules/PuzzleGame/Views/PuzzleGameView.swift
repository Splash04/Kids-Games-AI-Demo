//
//  PuzzleGameView.swift
//  KidsGamesApp
//
//  Feature 2 main container: level label, tile grid, and the auto-advancing
//  level-complete overlay. Restores the saved level from GameProgressService.
//

import SwiftUI

struct PuzzleGameView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var logic = PuzzleGameLogic()
    @State private var showInstruction = true

    private let columns = [
        GridItem(.adaptive(minimum: DesignMetrics.tileMinSize), spacing: DesignMetrics.spacing)
    ]

    var body: some View {
        VStack(spacing: DesignMetrics.spacing) {
            Text("puzzle.level \(logic.level)")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.kgText)
                .accessibilityIdentifier("puzzle.level")

            // Below the label, not over it (KG-041): the grid starts under the
            // snackbar and moves up when it fades.
            KGInstructionSnackbar(textKey: "puzzle.hint", symbolName: "hand.tap.fill", isPresented: $showInstruction)

            ScrollView {
                LazyVGrid(columns: columns, spacing: DesignMetrics.spacing) {
                    ForEach(Array(logic.tiles.enumerated()), id: \.element.id) { index, tile in
                        TileView(
                            tile: tile,
                            languageCode: services.localization.currentLanguage.rawValue
                        ) {
                            logic.tapTile(at: index)
                        }
                    }
                }
                .padding(DesignMetrics.spacing)
            }
        }
        .kgGentleAnimation(value: logic.tiles, reduceMotion: reduceMotion)
        .overlay {
            if logic.phase == .levelComplete {
                LevelCompleteView()
                    .transition(.opacity)
            }
        }
        .onChange(of: logic.phase) { _, phase in
            switch phase {
            case .mismatch:
                // Spec: flip both back after 1s.
                Task {
                    try? await Task.sleep(for: .seconds(1))
                    logic.resolveMismatch()
                }
            case .levelComplete:
                services.analytics.logLevelComplete(.puzzle, level: logic.level)
                services.progress.setLevel(logic.level + 1, for: .puzzle)
                // Spec: auto-advance after 2s.
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    logic.advanceToNextLevel()
                }
            default:
                break
            }
        }
        .onAppear {
            if logic.tiles.isEmpty {
                let symbols = services.contentPacks.enabledSymbols(
                    for: services.localization.currentLanguage.rawValue
                )
                logic.startLevel(services.progress.progress(for: .puzzle).currentLevel, symbols: symbols)
            }
        }
    }
}

#Preview {
    PuzzleGameView()
        .environment(PreviewSupport.services())
}

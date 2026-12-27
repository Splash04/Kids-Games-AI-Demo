//
//  KGStyleGallery.swift
//  KidsGamesApp
//
//  Every play-style component on one screen: the reference an agent copies from and the image the
//  snapshot tests review (.okf/design/play-style.md). DEBUG only. Launch the app with
//  `-style-gallery` to see it with real glass; it reuses existing catalog strings, so it adds none.
//

#if DEBUG
import SwiftUI

struct KGStyleGallery: View {
    var world = KGWorld.sky

    /// True when the app was launched with `-style-gallery`.
    static let isRequestedAtLaunch = ProcessInfo.processInfo.arguments.contains("-style-gallery")

    var body: some View {
        KGLayoutReader { layout in
            ZStack {
                KGBackdrop()
                ScrollView {
                    VStack(spacing: layout.spacing * 1.5) {
                        header
                        cards(layout)
                        buttons(layout)
                        KGCelebrationCard(title: "findapair.levelComplete", stars: (earned: 2, total: 3)) {
                            Button("common.ok") {}
                                .buttonStyle(.kgChunky(.mint))
                        }
                    }
                    .padding(layout.margin)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .environment(\.kgWorld, world)
    }

    private var header: some View {
        KGGlassGroup {
            HStack(spacing: 12) {
                KGIconButton(systemName: "chevron.backward", label: "common.back") {}
                Text("menu.title")
                    .font(.kgDisplay)
                    .foregroundStyle(Color.kgText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                KGStatPill(systemName: "star.fill", value: "12", label: "findapair.levelComplete", tint: KGHue.sun.base)
                KGIconButton(systemName: "gearshape.fill", label: "menu.settings") {}
            }
        }
    }

    private func cards(_ layout: KGLayout) -> some View {
        let columns = layout.scale == .compact && !layout.isWide ? 2 : 3
        let cardHeight = layout.buttonHeight * 2.4
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: layout.spacing), count: columns),
            spacing: layout.spacing
        ) {
            ForEach(GameCatalog.all) { game in
                KGGameCard(title: game.nameKey, world: game.id.world, isLocked: !game.isFree, action: {}, art: {
                    GameIconView(icon: game.icon, tint: game.id.world.primary.deep, size: layout.buttonHeight * 0.8)
                })
                .frame(height: cardHeight)
            }
        }
    }

    private func buttons(_ layout: KGLayout) -> some View {
        HStack(spacing: layout.spacing) {
            Button("common.ok") {}
                .buttonStyle(.kgChunky)
            Button("common.done", systemImage: "checkmark") {}
                .buttonStyle(.kgChunky(.sun))
            Button("common.delete") {}
                .buttonStyle(.kgChunky(.apricot))
                .disabled(true)
        }
    }
}

#Preview("iPhone") {
    KGStyleGallery()
}

#Preview("Berry world") {
    KGStyleGallery(world: .berry)
}
#endif

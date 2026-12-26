//
//  KGGameCard.swift
//  KidsGamesApp
//
//  A game's card in the play style: a chunky surface in the game's world colour, the game's art in
//  a soft spotlight, and its name on a glass strip. A locked game keeps its place and its name,
//  dims its art and shows a lock — shape and label, never colour alone.
//

import SwiftUI

struct KGGameCard<Art: View>: View {
    let title: LocalizedStringKey
    let world: KGWorld
    var isLocked = false
    /// A short tile (iPhone landscape): tighter padding and a smaller spotlight.
    var isCompact = false
    let action: () -> Void
    @ViewBuilder let art: () -> Art

    var body: some View {
        Button(action: action) {
            KGGameCardFace(title: title, world: world, isLocked: isLocked, isCompact: isCompact, art: art)
        }
        .buttonStyle(KGGameCardButtonStyle(world: world))
        .accessibilityLabel(Text(title))
        .accessibilityHint(isLocked ? Text("game.locked") : Text(verbatim: ""))
    }
}

/// The card's content without the surface, so a snapshot or a non-button use can place it.
struct KGGameCardFace<Art: View>: View {
    let title: LocalizedStringKey
    let world: KGWorld
    var isLocked = false
    var isCompact = false
    @ViewBuilder let art: () -> Art

    @Environment(\.kgLayout) private var layout

    private var spotlight: CGFloat { isCompact ? 80 : 140 }

    var body: some View {
        VStack(spacing: isCompact ? 4 : 8) {
            art()
                .saturation(isLocked ? 0.2 : 1)
                .opacity(isLocked ? 0.65 : 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    Circle().fill(RadialGradient(
                        colors: [.white.opacity(0.75), .white.opacity(0)],
                        center: .center, startRadius: 0, endRadius: spotlight / 2
                    ))
                    .frame(width: spotlight, height: spotlight)
                }
            Text(title)
                .font(.kgHeadline)
                .foregroundStyle(Color.kgText)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, isCompact ? 2 : 6)
                .frame(maxWidth: .infinity)
                .kgGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(isCompact ? 6 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.kgText)
                    .frame(width: 36, height: 36)
                    .kgGlass(in: Circle())
                    .padding(8)
                    .accessibilityHidden(true)
            }
        }
        .background(alignment: .topLeading) {
            Circle()
                .fill(world.secondary.light.opacity(0.6))
                .frame(width: 110, height: 110)
                .offset(x: -36, y: -40)
        }
        .clipShape(RoundedRectangle(cornerRadius: layout.cornerRadius, style: .continuous))
    }
}

struct KGGameCardButtonStyle: ButtonStyle {
    let world: KGWorld

    func makeBody(configuration: Configuration) -> some View {
        KGGameCardBody(configuration: configuration, world: world)
    }
}

private struct KGGameCardBody: View {
    let configuration: ButtonStyleConfiguration
    let world: KGWorld

    @Environment(\.kgLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .modifier(KGChunkySurface(
                hue: world.primary,
                isPressed: configuration.isPressed,
                cornerRadius: layout.cornerRadius,
                depth: layout.lipDepth,
                reduceMotion: reduceMotion
            ))
    }
}

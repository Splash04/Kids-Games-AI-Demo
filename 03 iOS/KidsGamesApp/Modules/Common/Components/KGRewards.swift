//
//  KGRewards.swift
//  KidsGamesApp
//
//  Progress and praise in the play style: a star meter, a celebration card and the one entrance
//  they share. Praise never ranks or punishes: an unearned star is an outline waiting to be
//  filled, not a loss. Motion stays inside KGSafeMotion: one slow float, no burst, no repeat.
//

import SwiftUI

/// `earned` of `total` stars. A filled star and an outline differ in shape, not only colour.
struct KGStarMeter: View {
    let earned: Int
    let total: Int
    let label: LocalizedStringKey
    var starSize: CGFloat = 34

    var body: some View {
        HStack(spacing: starSize * 0.2) {
            ForEach(0..<max(total, 0), id: \.self) { index in
                let isEarned = index < earned
                Image(systemName: isEarned ? "star.fill" : "star")
                    .font(.system(size: starSize, weight: .bold, design: .rounded))
                    .foregroundStyle(isEarned ? KGHue.sun.base : Color.kgText.opacity(0.35))
                    .shadow(color: isEarned ? KGHue.sun.deep : .clear, radius: 0, y: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(verbatim: "\(min(max(earned, 0), max(total, 0)))/\(max(total, 0))"))
    }
}

/// The end-of-round card: a medallion, a short title, optional stars, and the caller's actions.
struct KGCelebrationCard<Actions: View>: View {
    let title: LocalizedStringKey
    var stars: (earned: Int, total: Int)?
    @ViewBuilder let actions: () -> Actions

    @Environment(\.kgLayout) private var layout

    var body: some View {
        KGGlassPanel {
            VStack(spacing: layout.spacing) {
                medallion
                Text(title)
                    .font(.kgDisplay)
                    .foregroundStyle(Color.kgText)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                if let stars {
                    KGStarMeter(earned: stars.earned, total: stars.total, label: title)
                }
                actions()
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var medallion: some View {
        let side = layout.buttonHeight * 1.25
        return Image(systemName: "star.fill")
            .font(.system(size: side * 0.5, weight: .bold, design: .rounded))
            .foregroundStyle(Color.white)
            .shadow(color: KGHue.sun.deep, radius: 0, y: 2)
            .frame(width: side, height: side)
            .background {
                Circle().fill(LinearGradient(colors: [KGHue.sun.light, KGHue.sun.base], startPoint: .top, endPoint: .bottom))
                    .overlay { Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 3) }
                    .background { Circle().fill(KGHue.sun.deep).offset(y: 4) }
            }
            .accessibilityHidden(true)
    }
}

extension KGCelebrationCard where Actions == EmptyView {
    init(title: LocalizedStringKey, stars: (earned: Int, total: Int)? = nil) {
        self.init(title: title, stars: stars) { EmptyView() }
    }
}

/// One slow float into place; under Reduce Motion a cross-fade with no movement.
struct KGFloatIn: ViewModifier {
    let isShown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let duration: TimeInterval = 0.45
    static let startScale: CGFloat = 0.92
    static let startOffset: CGFloat = 16

    func body(content: Content) -> some View {
        let settled = isShown || reduceMotion
        content
            .opacity(isShown ? 1 : 0)
            .scaleEffect(settled ? 1 : Self.startScale)
            .offset(y: settled ? 0 : Self.startOffset)
            .animation(.easeOut(duration: reduceMotion ? KGSafeMotion.minCrossFade : Self.duration), value: isShown)
    }
}

extension View {
    /// Shows this view with the shared entrance when `isShown` turns true.
    func kgFloatIn(_ isShown: Bool) -> some View {
        modifier(KGFloatIn(isShown: isShown))
    }
}

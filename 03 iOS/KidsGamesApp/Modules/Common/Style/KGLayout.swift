//
//  KGLayout.swift
//  KidsGamesApp
//
//  Size-driven metrics and type for the play style (.okf/design/play-style.md). One layout comes
//  from the size a screen is given, never from the device idiom or an orientation flag
//  (screen-orientation.md rule 1), so iPhone, iPad, Split View and Stage Manager share one path.
//

import SwiftUI

struct KGLayout: Equatable, Sendable {
    /// Chosen from the shorter side, so a rotation never changes the scale.
    enum Scale: Sendable, CaseIterable {
        /// iPhone, and an iPad app in a narrow Split View.
        case compact
        /// iPad 11".
        case regular
        /// iPad 13".
        case large
    }

    let scale: Scale
    /// Under 500 pt of height (iPhone landscape): chrome shrinks so the playfield keeps its room.
    let isShort: Bool
    let isWide: Bool

    static let regularShortSide: CGFloat = 600
    static let largeShortSide: CGFloat = 900
    /// Below this height a layout is short. The game chrome uses the same 500 pt
    /// (`GameChromeLayout.shortHeight`); a shared layer cannot import it, so a test holds them equal.
    static let shortHeight: CGFloat = 500

    static func make(for size: CGSize) -> KGLayout {
        let shortSide = min(size.width, size.height)
        let scale: Scale = shortSide < regularShortSide ? .compact : (shortSide < largeShortSide ? .regular : .large)
        return KGLayout(scale: scale, isShort: size.height < shortHeight, isWide: size.width > size.height)
    }

    /// Screen edge to content.
    var margin: CGFloat { pick(16, 24, 32) }
    /// Between sibling components.
    var spacing: CGFloat { pick(12, 16, 20) }
    var cornerRadius: CGFloat { pick(24, 28, 32) }
    /// A child's primary action: at or above the 64 pt game target on every size.
    var buttonHeight: CGFloat { pick(64, 72, 80) }
    /// Glass chrome buttons (back, settings): above the 44 pt floor even in a short layout.
    var iconButtonSize: CGFloat { isShort ? 48 : pick(56, 64, 72) }
    /// How far a chunky surface stands off its lip, and travels when pressed.
    var lipDepth: CGFloat { pick(5, 6, 7) }
    /// Panels stop growing here, so an iPad does not stretch a sentence across the screen.
    var panelMaxWidth: CGFloat { pick(520, 560, 640) }

    private func pick(_ compact: CGFloat, _ regular: CGFloat, _ large: CGFloat) -> CGFloat {
        switch scale {
        case .compact: compact
        case .regular: regular
        case .large: large
        }
    }
}

extension EnvironmentValues {
    /// The layout of the enclosing `KGLayoutReader`; an iPhone portrait layout outside one.
    @Entry var kgLayout = KGLayout.make(for: CGSize(width: 390, height: 844))
}

/// Measures the space it is given and hands its content the matching `KGLayout`.
/// Put one at the root of a screen; components below read `\.kgLayout`.
struct KGLayoutReader<Content: View>: View {
    @ViewBuilder let content: (KGLayout) -> Content

    var body: some View {
        GeometryReader { proxy in
            let layout = KGLayout.make(for: proxy.size)
            content(layout)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .environment(\.kgLayout, layout)
        }
    }
}

/// Rounded, heavy type on the system semantic styles, so every size follows Dynamic Type.
extension Font {
    /// Screen titles and celebration words.
    static let kgDisplay = Font.system(.largeTitle, design: .rounded, weight: .heavy)
    static let kgTitle = Font.system(.title, design: .rounded, weight: .bold)
    /// Buttons, card labels and HUD values.
    static let kgHeadline = Font.system(.title3, design: .rounded, weight: .bold)
    static let kgBody = Font.system(.body, design: .rounded, weight: .semibold)
}

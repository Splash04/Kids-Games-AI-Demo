// DEMO: simplified. The production version also renders custom vector icons for removed games.
//
//  GameIcon.swift
//  KidsGamesApp
//

import SwiftUI

struct GameIconView: View {
    let icon: GameIcon
    let tint: Color
    var size: CGFloat = 52

    var body: some View {
        switch icon {
        case let .system(name):
            Image(systemName: name)
                .font(.system(size: size))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
        }
    }
}

//
//  LevelCompleteView.swift
//  KidsGamesApp
//
//  Congratulations overlay shown when all pairs are matched (Feature 2).
//  The parent view auto-advances to the next level after 2 seconds.
//

import SwiftUI

struct LevelCompleteView: View {
    var body: some View {
        VStack(spacing: DesignMetrics.spacing) {
            Image(systemName: "star.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.kgAccent)
            Text("findapair.levelComplete")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(Color.kgText)
        }
        .padding(40)
        .background(
            RoundedRectangle(cornerRadius: DesignMetrics.cornerRadius)
                .fill(.white)
                .shadow(color: .black.opacity(0.1), radius: 12)
        )
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    LevelCompleteView()
}

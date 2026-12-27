//
//  ParentControlsView+Packs.swift
//  KidsGamesApp
//
//  Entry link in ParentControlsView for Find a Pair content packs (KG-121).
//  Already behind PINGateView; no pack UI appears in child-facing screens.
//

import SwiftUI

extension ParentControlsView {
    func contentPacksSection(enabledCount: Int) -> some View {
        Section("parent.packs.title") {
            NavigationLink {
                ContentPacksView(onOpenPaywall: onOpenPaywall)
            } label: {
                HStack {
                    Label("parent.packs.manage", systemImage: "square.grid.2x2.fill")
                    Spacer()
                    Text("\(enabledCount)")
                        .foregroundStyle(Color.kgText.opacity(0.7))
                }
            }
            .accessibilityIdentifier("parent.packs.open")
        }
    }
}

//
//  KGInstructionSnackbar.swift
//  KidsGamesApp
//
//  KG-006: one reusable, transient first-action instruction shown at the top
//  of a game for a fixed lifetime, instead of a permanent hint that both
//  consumes gameplay layout space and duplicates the same text as a
//  VoiceOver-only accessibility hint. Auto-dismisses after `duration`
//  (default 7s per product decision). The optional symbol does a gentle,
//  non-flashing pulse to demonstrate the first action, and collapses to a
//  static icon under Reduce Motion.
//
//  KG-041: the capsule is fully opaque, so the text is always kgText on
//  kgBackground whatever the game draws underneath, and it lets touches
//  through to the game (overlay rule 8 in screen-orientation.md). A game
//  places it where it covers no label or HUD.
//

import SwiftUI

struct KGInstructionSnackbar: View {
    let textKey: LocalizedStringKey
    var symbolName: String?
    var duration: TimeInterval = 7
    @Binding var isPresented: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        if isPresented {
            HStack(spacing: 8) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.title3)
                        .foregroundStyle(Color.kgText)
                        .scaleEffect(reduceMotion ? 1 : (pulse ? 1.15 : 1))
                }
                Text(textKey)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.kgText)
                    // In a game's own stack (Find a Pair) the text keeps its full height
                    // instead of being squeezed by the grid in short layouts.
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, DesignMetrics.spacing)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.kgBackground))
            .padding(.top, 8)
            .allowsHitTesting(false)
            .transition(.opacity)
            .accessibilityElement(children: .combine)
            .task(id: isPresented) {
                guard isPresented else { return }
                if !reduceMotion {
                    withAnimation(.kgPulse) {
                        pulse = true
                    }
                }
                try? await Task.sleep(for: .seconds(duration))
                withAnimation(.easeInOut(duration: DesignMetrics.animationDuration)) {
                    isPresented = false
                }
            }
        }
    }
}

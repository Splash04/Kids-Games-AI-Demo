// DEMO: simplified. Uses the Find a Pair card icon instead of PosedCharacterView(character: .dog) because the demo ships the games list without the companion pet screen.
//
//  LaunchScreenView.swift
//  KidsGamesApp
//
//  Animated welcome screen shown while the store restores and transitioning smoothly into the
//  game menu. Calm, low-contrast, and Reduce-Motion-safe.
//

import SwiftUI

struct LaunchScreenView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared: Bool
    @State private var activeDot = 0

    private static let dotColors: [KGHue] = [.sky, .mint, .sun]

    init(startsAppeared: Bool = false) {
        _appeared = State(initialValue: startsAppeared)
    }

    var body: some View {
        ZStack {
            KGBackdrop()

            VStack(spacing: 24) {
                emblem
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.88)
                    .opacity(appeared || reduceMotion ? 1 : 0)

                Text(verbatim: "Kids Games")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.kgText)
                    .offset(y: appeared || reduceMotion ? 0 : 12)
                    .opacity(appeared || reduceMotion ? 1 : 0)

                loadingDots
                    .opacity(appeared || reduceMotion ? 1 : 0)
            }
            .padding(32)
        }
        .environment(\.kgWorld, .meadow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Kids Games"))
        .accessibilityIdentifier("launch.screen")
        .onAppear {
            guard !reduceMotion else {
                appeared = true
                return
            }
            withAnimation(.spring(duration: 0.6, bounce: 0.25)) {
                appeared = true
            }
        }
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(520))
                guard !Task.isCancelled else { break }
                withAnimation(.easeInOut(duration: 0.35)) {
                    activeDot = (activeDot + 1) % Self.dotColors.count
                }
            }
        }
    }

    private var emblem: some View {
        ZStack {
            Circle()
                .fill(KGHue.sky.light.opacity(0.45))
                .frame(width: 210, height: 210)

            Circle()
                .fill(.white.opacity(0.78))
                .frame(width: 174, height: 174)
                .overlay {
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.95), KGHue.mint.light.opacity(0.6)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 3
                        )
                }
                .shadow(color: KGHue.sky.deep.opacity(0.14), radius: 18, y: 10)

            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.system(size: 72, weight: .semibold))
                .foregroundStyle(KGHue.sky.deep)
                .symbolRenderingMode(.hierarchical)
        }
    }

    private var loadingDots: some View {
        HStack(spacing: 10) {
            ForEach(Self.dotColors.indices, id: \.self) { index in
                let isActive = reduceMotion || activeDot == index
                Circle()
                    .fill(Self.dotColors[index].base)
                    .frame(width: 12, height: 12)
                    .scaleEffect(isActive && !reduceMotion ? 1.2 : 0.9)
                    .opacity(isActive ? 1 : 0.45)
            }
        }
        .padding(.top, 4)
        .accessibilityHidden(true)
    }
}

#Preview {
    LaunchScreenView()
}

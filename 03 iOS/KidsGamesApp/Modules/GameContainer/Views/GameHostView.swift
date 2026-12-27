// DEMO: simplified. The production version also hosts the other game modules.
//
//  GameHostView.swift
//  KidsGamesApp
//
//  Hosts a running game: keeps the glass back button always visible (Feature 1) in a compact,
//  size-driven chrome instead of the system navigation bar (KG-031), over the game's world backdrop,
//  records the play session on exit, and enforces parental time limits with
//  a gentle warning banner followed by a return to the menu.
//

import SwiftUI

/// What the host calls when a game closes because its daily limit ran out. A struct, because an
/// environment entry cannot hold a bare closure.
struct GameTimeUpAction {
    let run: () -> Void
}

extension EnvironmentValues {
    /// Set by a menu that wants to hear that a game closed because its daily limit ran out (KG-083:
    /// the yard's toy box). Nil leaves the host's behaviour as it was: the alert just dismisses.
    @Entry var gameTimeUp: GameTimeUpAction?
}

struct GameHostView: View {
    let gameID: GameID
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @Environment(\.gameTimeUp) private var gameTimeUp
    @State private var sessionStart = Date()
    @State private var warningMinutes: Int?
    @State private var timeIsUp = false
    @State private var chrome = GameChromeLayout.header(height: GameChromeLayout.headerHeight)

    var body: some View {
        ZStack {
            KGBackdrop()
            VStack(spacing: 0) {
                if case let .header(height) = chrome {
                    headerRow(height: height)
                }
                gameArea
                    .safeAreaInset(edge: .leading, spacing: 0) {
                        if case let .column(width) = chrome {
                            columnChrome(width: width)
                        }
                    }
            }
            if let frame = chrome.gutterButtonFrame {
                gutterChrome(frame: frame)
            }
        }
        .environment(\.kgWorld, gameID.world)
        .background(measureWindow)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task { await monitorTimeLimit() }
        .alert("timeup.title", isPresented: $timeIsUp) {
            Button("common.ok") {
                gameTimeUp?.run()
                dismiss()
            }
        } message: {
            Text("timeup.message")
        }
        .onDisappear { endSession() }
    }

    /// The game and its time-warning banner. It stays at the same place in the view tree in every
    /// chrome style, so a rotation never rebuilds the game and loses its state.
    private var gameArea: some View {
        ZStack {
            gameView
            if let warningMinutes {
                VStack {
                    Text("timewarning \(warningMinutes)")
                        .font(.kgBody)
                        .foregroundStyle(Color.kgText)
                        .padding(.horizontal, DesignMetrics.spacing)
                        .padding(.vertical, 10)
                        .kgGlass(tint: KGHue.sun.base, in: Capsule())
                        .padding(.top, 8)
                    Spacer()
                }
                .transition(.opacity)
            }
        }
    }

    /// Reads the window's safe-area insets and rebuilds its full size from them. The reader stays
    /// inside the safe area on purpose: a reader that ignores the safe area can report zero insets,
    /// which would hide the notch gutter.
    private var measureWindow: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let window = CGSize(
                width: proxy.size.width + insets.leading + insets.trailing,
                height: proxy.size.height + insets.top + insets.bottom
            )
            Color.clear
                .onChange(of: WindowMetrics(size: window, safeArea: insets), initial: true) { _, metrics in
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        chrome = GameChromeLayout.make(size: metrics.size, safeArea: metrics.safeArea)
                    }
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct WindowMetrics: Equatable {
        let size: CGSize
        let safeArea: EdgeInsets
    }

    // MARK: Chrome

    private func headerRow(height: CGFloat) -> some View {
        ZStack {
            // Clear of the back button on both sides, so the title stays centred. It wraps rather than
            // truncating at large text sizes, and the row grows to fit it (KG-042).
            Text(GameCatalog.info(for: gameID).nameKey)
                .font(.kgHeadline)
                .foregroundStyle(Color.kgText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, GameChromeLayout.buttonSize + DesignMetrics.spacing)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(screenIdentifier)
            HStack {
                backButton
                Spacer(minLength: 0)
            }
            .padding(.leading, 4)
        }
        .frame(minHeight: height)
    }

    /// The back button inside a safe-area inset that is already empty, so it covers no game content.
    private func gutterChrome(frame: CGRect) -> some View {
        Color.clear
            .allowsHitTesting(false)
            .ignoresSafeArea()
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    accessibleTitle
                    backButton
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
    }

    private func columnChrome(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack {
                accessibleTitle
                backButton
            }
            .padding(.top, GameChromeLayout.buttonInset)
            Spacer(minLength: 0)
        }
        .frame(width: width)
    }

    /// The game name for VoiceOver when the screen draws no title. It is a real, drawn `Text` with a
    /// clear foreground, 1 pt square, rather than a view at zero opacity: SwiftUI leaves a fully
    /// transparent view out of the accessibility tree, but keeps a clear-coloured one in it.
    private var accessibleTitle: some View {
        Text(GameCatalog.info(for: gameID).nameKey)
            .font(.caption2)
            .foregroundStyle(Color.clear)
            .lineLimit(1)
            .frame(width: 1, height: 1)
            .clipped()
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(screenIdentifier)
            .allowsHitTesting(false)
    }

    /// Names the open game for the UI smoke run (KG-035). The header's title and `accessibleTitle`
    /// are the one element every chrome style draws, so the identifier sits on both.
    private var screenIdentifier: String { "game.screen.\(gameID.rawValue)" }

    private var backButton: some View {
        KGIconButton(systemName: "chevron.backward", label: "common.back", size: GameChromeLayout.buttonSize) {
            dismiss()
        }
        .accessibilityIdentifier("game.back")
    }

    @ViewBuilder
    private var gameView: some View {
        switch gameID {
        case .findAPair: FindAPairGameView()
        }
    }

    /// Checks the remaining allowance every 30s: warns near the threshold,
    /// then gently ends the session when the limit is reached.
    private func monitorTimeLimit() async {
        while !Task.isCancelled {
            let elapsed = Date().timeIntervalSince(sessionStart)
            if let remaining = services.timeLimits.remainingTime(for: gameID) {
                let effectiveRemaining = remaining - elapsed
                let threshold = services.timeLimits.settings(for: gameID)?.warningThreshold ?? 5
                if effectiveRemaining <= 0 {
                    timeIsUp = true
                    return
                } else if effectiveRemaining <= TimeInterval(threshold * 60) {
                    warningMinutes = max(1, Int(effectiveRemaining / 60))
                } else {
                    warningMinutes = nil
                }
            }
            try? await Task.sleep(for: .seconds(30))
        }
    }

    private func endSession() {
        let duration = Date().timeIntervalSince(sessionStart)
        services.timeLimits.recordGameTime(gameID, duration: duration)
        services.analytics.logGameEnd(gameID, duration: duration)
        services.progress.recordSession(gameID, duration: duration)
    }
}

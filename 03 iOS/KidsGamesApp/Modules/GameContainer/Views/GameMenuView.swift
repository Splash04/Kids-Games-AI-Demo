//
//  GameMenuView.swift
//  KidsGamesApp
//
//  Feature 1: App Container & Game Menu. A distraction-free grid of games;
//  locked games show a lock and open the subscription prompt; time-limited
//  games show a gentle "time for a break" message.
//

import SwiftUI

struct GameMenuView: View {
    @Environment(AppServices.self) private var services
    @State private var path: [GameID] = []
    @State private var showParentControls = false
    @State private var subscriptionPromptGame: GameID?
    @State private var pendingSubscriptionPromptGame: GameID?
    @State private var showTimeUpAlert = false
    /// Applied only when the menu appears, never mid-game (KG-120).
    @State private var visibleGames: [GameInfo] = GameCatalog.all
    /// Set when the grid is the yard's toy box: the header then leads with a button back to the yard.
    /// Nil when the grid is the home screen, which then looks and works as it always did.
    var onClose: (() -> Void)?
    /// Set with `onClose` by the yard: a game that closes because its daily limit ran out tells the
    /// yard first, and the toy box closes too, so she lands in the yard. Nil: nothing changes.
    var onGameTimeUp: (() -> Void)?

    var body: some View {
        NavigationStack(path: $path) {
            KGLayoutReader { layout in
                ZStack {
                    KGBackdrop()
                    VStack(spacing: 0) {
                        header(layout)
                        GeometryReader { proxy in
                            let grid = GameGridLayout.make(
                                count: visibleGames.count,
                                available: CGSize(
                                    width: proxy.size.width - 2 * layout.margin,
                                    height: proxy.size.height - 2 * layout.margin
                                )
                            )
                            ScrollView {
                                GameGridView(
                                    games: visibleGames,
                                    layout: grid,
                                    isLocked: { !services.subscription.canAccessGame($0) },
                                    onTap: handleTap
                                )
                                .padding(layout.margin)
                            }
                            .scrollBounceBehavior(.basedOnSize)
                        }
                    }
                }
            }
            .environment(\.kgWorld, .sky)
            .navigationDestination(for: GameID.self) { gameID in
                GameHostView(gameID: gameID)
                    .environment(\.gameTimeUp, gameTimeUpAction)
            }
        }
        .sheet(
            isPresented: $showParentControls,
            onDismiss: {
                if let pending = pendingSubscriptionPromptGame {
                    pendingSubscriptionPromptGame = nil
                    subscriptionPromptGame = pending
                }
            },
            content: {
                PINGateView {
                    ParentControlsView(onOpenPaywall: {
                        pendingSubscriptionPromptGame = .findAPair
                        showParentControls = false
                    })
                }
            }
        )
        .sheet(item: $subscriptionPromptGame) { gameID in
            SubscriptionPromptView(requestedGame: gameID)
        }
        .alert("timeup.title", isPresented: $showTimeUpAlert) {
            Button("common.ok") {}
        } message: {
            Text("timeup.message")
        }
        .onAppear {
            visibleGames = services.remoteConfig.snapshot.visibleGames(from: GameCatalog.all)
        }
    }

    private var gameTimeUpAction: GameTimeUpAction? {
        guard let onGameTimeUp else { return nil }
        return GameTimeUpAction {
            onGameTimeUp()
            onClose?()
        }
    }

    private func header(_ layout: KGLayout) -> some View {
        HStack {
            if let onClose {
                KGIconButton(systemName: "house.fill", label: "toybox.close", action: onClose)
                    .accessibilityIdentifier("toybox.close")
            }
            Text("menu.title")
                .font(.kgDisplay)
                .foregroundStyle(Color.kgText)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            KGIconButton(systemName: "gearshape.fill", label: "menu.settings") {
                showParentControls = true
            }
            .accessibilityIdentifier("menu.settings")
        }
        .padding(.horizontal, layout.margin)
        .padding(.vertical, 8)
    }

    private func handleTap(_ gameID: GameID) {
        guard services.subscription.canAccessGame(gameID) else {
            services.analytics.logEvent(type: "subscription_prompt_shown", gameID: gameID.rawValue)
            subscriptionPromptGame = gameID
            return
        }
        guard !services.timeLimits.shouldCloseGame(gameID) else {
            showTimeUpAlert = true
            return
        }
        services.analytics.logGameStart(gameID)
        path.append(gameID)
    }
}

#Preview {
    GameMenuView()
        .environment(PreviewSupport.services())
}

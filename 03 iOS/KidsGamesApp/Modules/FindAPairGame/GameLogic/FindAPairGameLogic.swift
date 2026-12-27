//
//  FindAPairGameLogic.swift
//  KidsGamesApp
//
//  Feature 2 game logic: pair-matching with no timer, no lives, no score.
//  State machine: waitingForFirst → waitingForSecond → (matched | mismatch)
//  → levelComplete. Pairs per level = level + 1, capped at 10.
//
//  The RNG is injectable so tests can drive a deterministic shuffle.
//

import Foundation
import Observation

@Observable
final class FindAPairGameLogic {
    struct Tile: Identifiable, Equatable {
        let id = UUID()
        let symbol: TileSymbol
        var state: TileState = .faceDown
    }

    enum TileState: Equatable {
        case faceDown
        case flipped
        case matched
    }

    enum Phase: Equatable {
        case waitingForFirst
        case waitingForSecond
        /// Two non-matching tiles are face up; the view calls
        /// `resolveMismatch()` after ~1s to flip them back.
        case mismatch
        case levelComplete
    }

    private(set) var level = 1
    private(set) var tiles: [Tile] = []
    private(set) var phase: Phase = .waitingForFirst
    private var activeSymbols: [TileSymbol] = TileSymbol.all
    private var firstIndex: Int?
    private var secondIndex: Int?

    /// Spec: tiles = (level * 2) + 2, i.e. pairs = level + 1, capped at 10 pairs.
    var pairCount: Int { min(level + 1, 10) }

    func startLevel(_ level: Int, symbols: [TileSymbol] = TileSymbol.all) {
        var rng = SystemRandomNumberGenerator()
        startLevel(level, symbols: symbols, using: &rng)
    }

    func startLevel<G: RandomNumberGenerator>(
        _ level: Int,
        symbols: [TileSymbol] = TileSymbol.all,
        using rng: inout G
    ) {
        self.level = max(1, level)
        let pool = symbols.isEmpty ? TileSymbol.all : symbols
        self.activeSymbols = pool
        var deck: [Tile] = []
        var shuffledSymbols = pool
        fisherYatesShuffle(&shuffledSymbols, using: &rng)
        var selected = Array(shuffledSymbols.prefix(pairCount))
        if selected.count < pairCount {
            // Top up from the bundled starter symbols when an enabled pack has fewer
            // unique tiles than the current level's pair count.
            let usedIDs = Set(selected.compactMap(\.id))
            var fallback = TileSymbol.all.filter { symbol in
                guard let id = symbol.id else { return !selected.contains(symbol) }
                return !usedIDs.contains(id)
            }
            fisherYatesShuffle(&fallback, using: &rng)
            selected.append(contentsOf: fallback.prefix(pairCount - selected.count))
        }
        for symbol in selected {
            deck.append(Tile(symbol: symbol))
            deck.append(Tile(symbol: symbol))
        }
        fisherYatesShuffle(&deck, using: &rng)
        tiles = deck
        phase = .waitingForFirst
        firstIndex = nil
        secondIndex = nil
    }

    func tapTile(at index: Int) {
        guard tiles.indices.contains(index) else { return }
        switch phase {
        case .mismatch, .levelComplete:
            return // input ignored while resolving / celebrating
        case .waitingForFirst:
            guard tiles[index].state == .faceDown else { return }
            tiles[index].state = .flipped
            firstIndex = index
            phase = .waitingForSecond
        case .waitingForSecond:
            guard let first = firstIndex, index != first,
                  tiles[index].state == .faceDown else { return }
            tiles[index].state = .flipped
            if tiles[index].symbol == tiles[first].symbol {
                tiles[index].state = .matched
                tiles[first].state = .matched
                firstIndex = nil
                phase = tiles.allSatisfy { $0.state == .matched } ? .levelComplete : .waitingForFirst
            } else {
                secondIndex = index
                phase = .mismatch
            }
        }
    }

    /// Flips both mismatched tiles back face down (view calls after a delay).
    func resolveMismatch() {
        guard phase == .mismatch else { return }
        if let first = firstIndex { tiles[first].state = .faceDown }
        if let second = secondIndex { tiles[second].state = .faceDown }
        firstIndex = nil
        secondIndex = nil
        phase = .waitingForFirst
    }

    /// Difficulty auto-increases; symbol supply caps the pairs at 10.
    func advanceToNextLevel() {
        startLevel(level + 1, symbols: activeSymbols)
    }

    /// Explicit Fisher–Yates per the spec.
    private func fisherYatesShuffle<T, G: RandomNumberGenerator>(_ array: inout [T], using rng: inout G) {
        guard array.count > 1 else { return }
        for i in stride(from: array.count - 1, through: 1, by: -1) {
            let j = Int.random(in: 0...i, using: &rng)
            if i != j { array.swapAt(i, j) }
        }
    }
}

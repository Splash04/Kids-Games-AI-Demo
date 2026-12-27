//
//  FindAPairGameLogicTests.swift
//  KidsGamesAppTests
//
//  Feature 2 logic: level sizing, Fisher–Yates shuffle integrity, match
//  detection, mismatch flip-back, and level completion.
//  Uses Swift Testing (the project's default MainActor isolation composes
//  cleanly with it, unlike XCTestCase subclassing under Swift 6).
//

@testable import KidsGamesApp
import Testing

struct FindAPairGameLogicTests {

    private func makeLogic(level: Int, seed: UInt64 = 42) -> FindAPairGameLogic {
        let logic = FindAPairGameLogic()
        var rng = SeededGenerator(seed: seed)
        logic.startLevel(level, using: &rng)
        return logic
    }

    @Test func tileCountFollowsSpec() {
        // Spec: tiles = (level * 2) + 2, capped at 10 pairs (20 tiles).
        #expect(makeLogic(level: 1).tiles.count == 4)
        #expect(makeLogic(level: 2).tiles.count == 6)
        #expect(makeLogic(level: 9).tiles.count == 20)
        #expect(makeLogic(level: 50).tiles.count == 20)
    }

    @Test func shuffleProducesPairsOfEverySymbol() {
        let logic = makeLogic(level: 3)
        var counts: [String: Int] = [:]
        for tile in logic.tiles {
            counts[tile.symbol.systemImage, default: 0] += 1
        }
        #expect(counts.count == 4) // level 3 → 4 pairs
        #expect(counts.values.allSatisfy { $0 == 2 })
    }

    @Test func shuffleIsDeterministicForSameSeed() {
        let firstOrder = makeLogic(level: 5, seed: 7).tiles.map(\.symbol.systemImage)
        let secondOrder = makeLogic(level: 5, seed: 7).tiles.map(\.symbol.systemImage)
        #expect(firstOrder == secondOrder)
    }

    @Test func matchingPairIsDetected() throws {
        let logic = makeLogic(level: 1)
        let (first, second) = try firstPairIndices(in: logic)
        logic.tapTile(at: first)
        #expect(logic.phase == .waitingForSecond)
        logic.tapTile(at: second)
        #expect(logic.tiles[first].state == .matched)
        #expect(logic.tiles[second].state == .matched)
    }

    @Test func mismatchFlipsBackAfterResolve() throws {
        let logic = makeLogic(level: 1)
        let (first, mismatch) = try firstMismatchIndices(in: logic)
        logic.tapTile(at: first)
        logic.tapTile(at: mismatch)
        #expect(logic.phase == .mismatch)
        // Input must be ignored while resolving.
        let before = logic.tiles
        logic.tapTile(at: 0)
        #expect(logic.tiles == before)

        logic.resolveMismatch()
        #expect(logic.tiles[first].state == .faceDown)
        #expect(logic.tiles[mismatch].state == .faceDown)
        #expect(logic.phase == .waitingForFirst)
    }

    @Test func completingAllPairsEndsLevel() {
        let logic = makeLogic(level: 1)
        var bySymbol: [String: [Int]] = [:]
        for (index, tile) in logic.tiles.enumerated() {
            bySymbol[tile.symbol.systemImage, default: []].append(index)
        }
        for indices in bySymbol.values {
            logic.tapTile(at: indices[0])
            logic.tapTile(at: indices[1])
        }
        #expect(logic.phase == .levelComplete)
        #expect(logic.tiles.allSatisfy { $0.state == .matched })
    }

    @Test func advanceIncreasesLevel() {
        let logic = makeLogic(level: 2)
        logic.advanceToNextLevel()
        #expect(logic.level == 3)
        #expect(logic.tiles.count == 8)
    }

    // MARK: - Helpers

    private func firstPairIndices(in logic: FindAPairGameLogic) throws -> (Int, Int) {
        let symbol = logic.tiles[0].symbol
        let partner = try #require(logic.tiles.indices.first { $0 != 0 && logic.tiles[$0].symbol == symbol })
        return (0, partner)
    }

    private func firstMismatchIndices(in logic: FindAPairGameLogic) throws -> (Int, Int) {
        let symbol = logic.tiles[0].symbol
        let other = try #require(logic.tiles.indices.first { logic.tiles[$0].symbol != symbol })
        return (0, other)
    }
}

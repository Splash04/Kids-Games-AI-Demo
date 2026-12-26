//
//  GameGridLayoutTests.swift
//  KidsGamesAppTests
//
//  The menu grid fits every tile in both orientations on the size matrix (KG-028), and a
//  catalogue too long for the screen falls back to scrolling.
//

import CoreGraphics
@testable import KidsGamesApp
import Testing

struct GameGridLayoutTests {
    private nonisolated struct Case: CustomTestStringConvertible, Sendable {
        let name: String
        let area: CGSize
        let columns: Int
        var testDescription: String { name }
    }

    private nonisolated static let iPhonePortrait = Case(name: "iPhone portrait", area: CGSize(width: 361, height: 667), columns: 2)
    private nonisolated static let iPhoneLandscape = Case(name: "iPhone landscape", area: CGSize(width: 702, height: 280), columns: 3)
    private nonisolated static let iPhoneSELandscape = Case(name: "iPhone SE landscape", area: CGSize(width: 603, height: 240), columns: 3)
    private nonisolated static let iPad11Portrait = Case(name: "iPad 11 portrait", area: CGSize(width: 788, height: 1044), columns: 2)
    private nonisolated static let iPad11Landscape = Case(name: "iPad 11 landscape", area: CGSize(width: 1148, height: 684), columns: 3)
    private nonisolated static let iPad13Portrait = Case(name: "iPad 13 portrait", area: CGSize(width: 1000, height: 1210), columns: 2)
    private nonisolated static let iPad13Landscape = Case(name: "iPad 13 landscape", area: CGSize(width: 1344, height: 872), columns: 3)

    private nonisolated static let matrix = [
        iPhonePortrait, iPhoneLandscape, iPhoneSELandscape,
        iPad11Portrait, iPad11Landscape, iPad13Portrait, iPad13Landscape
    ]

    private nonisolated static let pairs: [(portrait: Case, landscape: Case)] = [
        (iPhonePortrait, iPhoneLandscape),
        (iPad11Portrait, iPad11Landscape),
        (iPad13Portrait, iPad13Landscape)
    ]

    @Test(arguments: matrix)
    private func sixGamesFitWithoutScrolling(_ size: Case) {
        let layout = GameGridLayout.make(count: 6, available: size.area)
        let spacing = GameGridLayout.spacing
        let rows = (6 + layout.columns - 1) / layout.columns
        let usedWidth = CGFloat(layout.columns) * layout.tileSize.width + CGFloat(layout.columns - 1) * spacing
        let usedHeight = CGFloat(rows) * layout.tileSize.height + CGFloat(rows - 1) * spacing
        #expect(layout.columns == size.columns)
        #expect(!layout.scrolls)
        #expect(usedWidth <= size.area.width + 0.5)
        #expect(usedHeight <= size.area.height + 0.5)
        #expect(layout.tileSize.height >= GameGridLayout.minimumTileHeight)
        #expect(layout.tileSize.height <= GameGridLayout.maximumTileHeight)
    }

    @Test func portraitHasFewerColumnsThanLandscapeOnTheSameDevice() {
        for pair in Self.pairs {
            let portrait = GameGridLayout.make(count: 6, available: pair.portrait.area)
            let landscape = GameGridLayout.make(count: 6, available: pair.landscape.area)
            #expect(portrait.columns < landscape.columns)
        }
    }

    @Test func longCatalogueFallsBackToScrolling() {
        let layout = GameGridLayout.make(count: 24, available: Self.iPhoneLandscape.area)
        #expect(layout.scrolls)
        #expect(layout.columns >= 1)
        #expect(layout.tileSize.height == GameGridLayout.scrollingTileHeight)
    }

    @Test func emptyCatalogueDoesNotCrash() {
        let layout = GameGridLayout.make(count: 0, available: Self.iPhonePortrait.area)
        #expect(layout.columns == 1)
        #expect(!layout.scrolls)
    }

    @Test(arguments: matrix)
    private func iconSizeStaysInRange(_ size: Case) {
        let layout = GameGridLayout.make(count: 6, available: size.area)
        #expect((32...96).contains(layout.iconSize))
    }
}

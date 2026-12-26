// DEMO: simplified. Uses synthetic wide ground dimensions instead of excluded game layout constants.
//
//  TextureScaleTests.swift
//  KidsGamesAppTests
//

import CoreGraphics
@testable import KidsGamesApp
import Testing

struct TextureScaleTests {
    nonisolated static let matrix: [CGSize] = [
        CGSize(width: 390, height: 844), CGSize(width: 375, height: 667),
        CGSize(width: 820, height: 1180), CGSize(width: 1032, height: 1376)
    ].flatMap { [$0, CGSize(width: $0.height, height: $0.width)] }

    @Test func keepsThreeTimesUpToTheLimit() {
        #expect(TextureScale.scale(for: CGSize(width: 2730, height: 80)) == 3)
        for size in Self.matrix {
            #expect(TextureScale.scale(for: size) == 3, "\(size)")
        }
    }

    @Test func lowersTheScaleForWideTextures() {
        let ground = CGSize(width: 2752, height: 120)
        let pixels = ground.width * TextureScale.scale(for: ground)
        #expect(pixels <= TextureScale.maxPixels)
        #expect(pixels > 8150)
    }

    @Test(arguments: matrix)
    func pixelBoundHoldsOnTheSizeMatrix(_ window: CGSize) {
        for size in [window, CGSize(width: window.width * 2, height: 120)] {
            let scale = TextureScale.scale(for: size)
            #expect(max(size.width, size.height) * scale <= TextureScale.maxPixels, "\(size)")
        }
    }

    @Test func degenerateSizesKeepThePreferredScale() {
        for size in [CGSize.zero, CGSize(width: -10, height: -5),
                     CGSize(width: CGFloat.infinity, height: 10), CGSize(width: CGFloat.nan, height: 10)] {
            #expect(TextureScale.scale(for: size) == TextureScale.preferred, "\(size)")
        }
    }
}

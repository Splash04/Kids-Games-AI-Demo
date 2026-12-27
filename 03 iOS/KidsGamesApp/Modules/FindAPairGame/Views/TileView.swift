//
//  TileView.swift
//  KidsGamesApp
//
//  A single flippable card tile. Per the accessibility spec, the tile
//  always announces its hidden image via accessibilityLabel and its state
//  via accessibilityValue, so VoiceOver players can find matches.
//

import SwiftUI
import UIKit

struct TileView: View {
    let tile: FindAPairGameLogic.Tile
    var languageCode = "ru"
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isFaceUp: Bool { tile.state != .faceDown }

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: DesignMetrics.cornerRadius)
                    .fill(isFaceUp ? Color.white : Color.kgPrimary)
                if isFaceUp {
                    faceContent
                } else {
                    Image(systemName: "questionmark")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(minWidth: DesignMetrics.tileMinSize, minHeight: DesignMetrics.tileMinSize)
            .aspectRatio(1, contentMode: .fit)
            // Gentle 3D flip; collapses to a plain change under Reduce Motion.
            .rotation3DEffect(
                .degrees(isFaceUp && !reduceMotion ? 180 : 0),
                axis: (x: 0, y: 1, z: 0)
            )
            .opacity(tile.state == .matched ? 0.15 : 1)
        }
        .buttonStyle(KGButtonStyle())
        .disabled(tile.state == .matched)
        .accessibilityLabel(tile.symbol.localizedAccessibilityName(for: languageCode))
        .accessibilityValue(accessibilityState)
    }

    @ViewBuilder
    private var faceContent: some View {
        if let imageURL = tile.symbol.imageURL, let image = TileImageCache.image(at: imageURL) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(12)
        } else {
            Image(systemName: tile.symbol.systemImage)
                .font(.system(size: 40))
                .foregroundStyle(tintColor)
        }
    }

    private var accessibilityState: Text {
        switch tile.state {
        case .faceDown: Text("findapair.tile.faceDown")
        case .flipped: Text("findapair.tile.flipped")
        case .matched: Text("findapair.tile.matched")
        }
    }

    private var tintColor: Color {
        switch tile.symbol.tint {
        case .blue: .kgPrimary
        case .green: .kgSecondary
        case .orange: .kgAccent
        case .purple: Color(hex: 0x8B82B8)
        case .teal: Color(hex: 0x5FA8A0)
        case .pink: Color(hex: 0xC48FA3)
        case .yellow: Color(hex: 0xD9C27A)
        case .brown: Color(hex: 0x9C7B5E)
        case .gray: Color(hex: 0x9AA3AB)
        case .indigo: Color(hex: 0x6F7FB5)
        }
    }
}

/// Caches decoded pack tile images so flip animations never re-read PNGs from disk.
private enum TileImageCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let store = NSCache<NSString, UIImage>()
        store.countLimit = 64
        return store
    }()

    static func image(at url: URL) -> UIImage? {
        let key = url.path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let loaded = UIImage(contentsOfFile: url.path) else {
            return nil
        }
        cache.setObject(loaded, forKey: key)
        return loaded
    }
}

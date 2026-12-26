//
//  TextureScale.swift
//  KidsGamesApp
//
//  The render scale for SwiftUI art drawn into SpriteKit textures (KG-090): 3× unless the image would
//  be wider or taller than Metal's guaranteed 8192 px, then just low enough to fit. The iPad Pro 13"
//  landscape Runner ground (2752 pt) at 3× was 8256 px and aborted the simulator.
//

import CoreGraphics

nonisolated enum TextureScale {
    /// The longest texture side every supported GPU and the simulator accept.
    static let maxPixels: CGFloat = 8192
    static let preferred: CGFloat = 3

    /// `preferred`, lowered so `max(width, height) × scale ≤ maxPixels`. A zero, negative or
    /// non-finite size keeps `preferred`: there is nothing to bound.
    static func scale(for size: CGSize, preferred: CGFloat = preferred, maxPixels: CGFloat = maxPixels) -> CGFloat {
        let side = max(size.width, size.height)
        guard side.isFinite, side > 0 else { return preferred }
        return min(preferred, maxPixels / side)
    }
}

//
//  KGSafeMotion+SpriteKit.swift
//  KidsGamesApp
//
//  SpriteKit counterpart of the shared safe-motion helpers in DesignSystem.swift.
//

import SpriteKit

extension SKAction {
    /// Soft dip and return used when a game resets the player; depth and speed stay inside `KGSafeMotion`.
    static func kgResetDip() -> SKAction {
        .sequence([
            .fadeAlpha(to: KGSafeMotion.resetDipOpacity, duration: KGSafeMotion.resetDipHalfDuration),
            .fadeAlpha(to: 1, duration: KGSafeMotion.resetDipHalfDuration)
        ])
    }
}

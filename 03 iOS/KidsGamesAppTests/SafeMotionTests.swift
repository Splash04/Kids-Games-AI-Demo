//
//  SafeMotionTests.swift
//  KidsGamesAppTests
//

import CoreGraphics
@testable import KidsGamesApp
import SpriteKit
import Testing

struct SafeMotionTests {
    @Test func pulsePeriodKeepsFlashesUnderThreePerSecond() {
        #expect(KGSafeMotion.minPulsePeriod >= 1.5)
        #expect(1 / KGSafeMotion.minPulsePeriod < 3)
    }

    @Test func opacityDeltaIsBoundedAndDrivesTheResetDip() {
        #expect(KGSafeMotion.maxPulseOpacityDelta <= 0.3)
        #expect(abs(Double(KGSafeMotion.resetDipOpacity) - (1 - KGSafeMotion.maxPulseOpacityDelta)) < 0.0001)
    }

    @Test func repeatsParticlesAndCelebrationOpacityStayCapped() {
        #expect(KGSafeMotion.maxPulseRepeats <= 3)
        #expect(KGSafeMotion.maxParticles <= 12)
        #expect(KGSafeMotion.maxCelebrationOpacity <= 0.8)
    }

    @Test func crossFadesStayAboveTheirMinimums() {
        #expect(KGSafeMotion.minCrossFade >= 0.4)
        #expect(KGSafeMotion.minPaletteCrossFade >= 0.6)
    }

    @Test func poseChangeStaysInTheGentleBand() {
        #expect((0.3...0.5).contains(KGSafeMotion.poseChange))
        #expect(KGSafeMotion.poseChange >= KGSafeMotion.minCrossFade)
    }

    @Test func resetDipIsSlowEnough() {
        let dip = SKAction.kgResetDip()
        #expect(abs(dip.duration - 2 * KGSafeMotion.resetDipHalfDuration) < 0.0001)
        #expect(dip.duration >= 0.5)
    }
}

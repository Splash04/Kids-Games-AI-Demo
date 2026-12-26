//
//  SnapshotSmokeTests.swift
//
// snapshot-covers: "03 iOS/KidsGamesAppTests/Support/SnapshotSupport.swift"
//  Installed by bootstrap-agent-harness (G5). Proves the snapshot pipeline end to end: the
//  library is linked, a missing reference is recorded into the snapshot cache, and an
//  existing one is verified against. Deliberately project-free — fixed shapes, a fixed size,
//  light mode, no text (fonts are the first thing to differ between runtimes) — so it tests the
//  harness, not a screen. Replace it with a real screen's snapshot once there is one.
//
//  Runs only through `scripts/agent/snapshots.sh` (cache under `05 Snapshots/`).
//

#if canImport(SnapshotTesting) && canImport(Testing) && canImport(UIKit)
import SnapshotTesting
import SwiftUI
import Testing

@Suite(.enabled(if: SnapshotPolicy.hasRunFile, "snapshot suites run only through scripts/agent/snapshots.sh"))
@MainActor
struct SnapshotSmokeTests {
    @Test func pipelineRecordsAndVerifies() {
        let view = HStack(spacing: 12) {
            Circle().fill(Color.orange).frame(width: 40, height: 40)
            RoundedRectangle(cornerRadius: 8).fill(Color.blue).frame(width: 120, height: 40)
        }
        .frame(width: 200, height: 60)
        .background(Color.white)

        assertAppSnapshot(
            of: view,
            as: .image(
                perceptualPrecision: SnapshotPolicy.perceptualPrecision,
                layout: .fixed(width: 200, height: 60),
                traits: UITraitCollection(userInterfaceStyle: .light)
            )
        )
    }
}
#endif

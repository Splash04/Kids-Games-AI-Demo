//
//  WindowSnapshotting.swift
//  KidsGamesAppTests
//
//  A snapshot strategy that renders a SwiftUI view in a window of its own (KG-030). Liquid Glass
//  controls — switches, navigation titles — only render through `drawHierarchy`; plain
//  `layer.render` drops the switch knobs and whitens the title. The library's
//  `drawHierarchyInKeyWindow` borrows the app's real key window instead, so its size, safe area
//  and traits follow the shared simulator (rotation, window size, someone using it) and the same
//  code renders differently an hour later. Here every input is pinned: the window's frame, its
//  traits, a zero safe area, and the test host's interface orientation.
//

#if canImport(SnapshotTesting) && canImport(UIKit)
import SnapshotTesting
import SwiftUI
import UIKit
import XCTest
#if canImport(Testing)
import Testing
#endif

/// The traits a window snapshot pins. Every one of them would otherwise come from the simulator.
struct SnapshotTraits {
    var style: UIUserInterfaceStyle = .light
    var displayScale: CGFloat = 2
    var contentSize: UIContentSizeCategory = .large
    var horizontalSizeClass: UIUserInterfaceSizeClass
    var verticalSizeClass: UIUserInterfaceSizeClass

    static let iPhonePortrait = SnapshotTraits(horizontalSizeClass: .compact, verticalSizeClass: .regular)
    static let iPhoneLandscape = SnapshotTraits(horizontalSizeClass: .compact, verticalSizeClass: .compact)
    static let iPad = SnapshotTraits(horizontalSizeClass: .regular, verticalSizeClass: .regular)
}

extension Snapshotting where Value: View, Format == UIImage {
    /// The view at exactly `size`, drawn with `drawHierarchy` in a dedicated window.
    static func window(
        size: CGSize,
        traits: SnapshotTraits,
        precision: Float = 1,
        perceptualPrecision: Float = SnapshotPolicy.perceptualPrecision
    ) -> Snapshotting {
        Snapshotting<UIImage, UIImage>
            .image(precision: precision, perceptualPrecision: perceptualPrecision, scale: traits.displayScale)
            .pullback { view in
                MainActor.assumeIsolated {
                    WindowRenderer.pinHostToPortrait()
                    return WindowRenderer.render(view, size: size, traits: traits)
                }
            }
    }
}

@MainActor
private enum WindowRenderer {
    private static var scene: UIWindowScene {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            fatalError("Window snapshots need the test host application's window scene")
        }
        return scene
    }

    /// UIKit places a navigation bar by the host scene's interface orientation, whatever the
    /// window's size and traits say (measured in KG-030: the inline title sits 14 pt lower when
    /// the scene is in landscape). So the host goes back to portrait — the orientation the
    /// references were recorded in — before anything is drawn.
    static func pinHostToPortrait() {
        let scene = scene
        guard !scene.effectiveGeometry.interfaceOrientation.isPortrait else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        // The update arrives through the main run loop; spinning it here keeps the wait inside the
        // test, so a failure below is reported against the test that hit it.
        let deadline = Date.now.addingTimeInterval(3)
        while !scene.effectiveGeometry.interfaceOrientation.isPortrait, Date.now < deadline {
            RunLoop.main.run(mode: .default, before: Date.now.addingTimeInterval(0.05))
        }
        guard !scene.effectiveGeometry.interfaceOrientation.isPortrait else { return }
        reportIssue(
            "The test host did not rotate to portrait within 3 s, so this window snapshot cannot match "
                + "its portrait reference. Check that the app still supports portrait."
        )
    }

    private static func reportIssue(_ message: String) {
        #if canImport(Testing)
        if Test.current != nil {
            Issue.record(Comment(rawValue: message))
            return
        }
        #endif
        XCTFail(message)
    }

    static func render<V: View>(_ view: V, size: CGSize, traits: SnapshotTraits) -> UIImage {
        let window = UIWindow(windowScene: scene)
        apply(traits, to: &window.traitOverrides)
        let host = UIHostingController(rootView: view)
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        // Set after showing: a window scene may resize a window when it appears.
        window.frame = CGRect(origin: .zero, size: size)
        window.layoutIfNeeded()
        // The scene gives each of its windows the screen's insets (Dynamic Island, home indicator,
        // the sides in landscape) wherever the window sits. Cancel them, so the view's safe area is
        // zero — in UIKit too, where a NavigationStack's bar reads it.
        let insets = window.safeAreaInsets
        host.additionalSafeAreaInsets = UIEdgeInsets(
            top: -insets.top, left: -insets.left, bottom: -insets.bottom, right: -insets.right
        )
        window.layoutIfNeeded()

        let format = UIGraphicsImageRendererFormat()
        format.scale = traits.displayScale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    private static func apply(_ traits: SnapshotTraits, to overrides: inout UITraitOverrides) {
        overrides.userInterfaceStyle = traits.style
        overrides.displayScale = traits.displayScale
        overrides.preferredContentSizeCategory = traits.contentSize
        overrides.horizontalSizeClass = traits.horizontalSizeClass
        overrides.verticalSizeClass = traits.verticalSizeClass
        overrides.layoutDirection = .leftToRight
        overrides.legibilityWeight = .regular
        overrides.accessibilityContrast = .normal
    }
}
#endif

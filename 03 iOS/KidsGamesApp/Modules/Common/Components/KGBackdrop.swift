//
//  KGBackdrop.swift
//  KidsGamesApp
//
//  The light, steady background of a play-style screen: the world's colour fading into cloud, with
//  a few large soft shapes so glass has something to refract. Static and low-contrast by design
//  (photosensitive-safety.md): no pattern, no motion, no dark scene.
//

import SwiftUI

struct KGBackdrop: View {
    @Environment(\.kgWorld) private var world

    private struct Blob {
        let x: CGFloat
        let y: CGFloat
        let radius: CGFloat
        let usesSecondary: Bool
    }

    /// Positions and radii as fractions of the space, so every size gets the same composition.
    private static let blobs = [
        Blob(x: 0.08, y: 0.14, radius: 0.42, usesSecondary: true),
        Blob(x: 0.94, y: 0.3, radius: 0.36, usesSecondary: false),
        Blob(x: 0.72, y: 0.96, radius: 0.46, usesSecondary: true),
        Blob(x: 0.16, y: 0.82, radius: 0.3, usesSecondary: false)
    ]
    static let blobOpacity: Double = 0.5

    /// The top of the gradient: the world's light tone, lightened again so the scene stays bright.
    static func topColor(for world: KGWorld) -> Color {
        world.primary.light.kgBlend(.white, by: 0.2)
    }

    var body: some View {
        GeometryReader { proxy in
            let reach = max(proxy.size.width, proxy.size.height)
            ZStack {
                LinearGradient(
                    colors: [Self.topColor(for: world), .kgCloud],
                    startPoint: .top, endPoint: .bottom
                )
                ForEach(Self.blobs.indices, id: \.self) { index in
                    let blob = Self.blobs[index]
                    let color = blob.usesSecondary ? world.secondary.light : world.primary.light
                    let radius = reach * blob.radius
                    Circle()
                        .fill(RadialGradient(
                            colors: [color.opacity(Self.blobOpacity), color.opacity(0)],
                            center: .center, startRadius: 0, endRadius: radius
                        ))
                        .frame(width: radius * 2, height: radius * 2)
                        .position(x: proxy.size.width * blob.x, y: proxy.size.height * blob.y)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

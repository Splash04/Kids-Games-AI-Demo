//
//  LowPolyShape.swift
//  KidsGamesApp
//
//  2.5D low-poly vector art primitives (.okf/design/game-art.md): flat facets in unit space,
//  shaded light/mid/dark from one muted base color, so art reads as 3D without a 3D engine.
//

import SwiftUI

enum FacetShade: Hashable, Sendable {
    case highlight
    case light
    case mid
    case dark
}

struct Facet: Hashable, Sendable {
    /// Polygon corners in unit space: (0, 0) is the top-left of the drawing rect, (1, 1) the bottom-right.
    let points: [CGPoint]
    let shade: FacetShade
}

/// Derives every facet color from one base token so a whole piece stays inside the muted palette.
struct FacetShading: Sendable {
    let base: Color

    func color(for shade: FacetShade) -> Color {
        switch shade {
        case .highlight: .white.opacity(0.6)
        case .light: base.mix(with: .white, by: 0.4)
        case .mid: base
        case .dark: base.mix(with: .kgText, by: 0.3)
        }
    }
}

nonisolated struct FacetPolygon: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: Self.map(first, into: rect))
        for point in points.dropFirst() {
            path.addLine(to: Self.map(point, into: rect))
        }
        path.closeSubpath()
        return path
    }

    private static func map(_ point: CGPoint, into rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
    }
}

/// Draws facets back to front in the order given. Decorative: the owning view supplies accessibility.
struct LowPolyView: View {
    let facets: [Facet]
    let shading: FacetShading

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            for facet in facets {
                let path = FacetPolygon(points: facet.points).path(in: rect)
                let color = shading.color(for: facet.shade)
                context.fill(path, with: .color(color))
                // A hairline in the same color closes anti-aliasing seams between neighboring facets.
                if facet.shade != .highlight {
                    context.stroke(path, with: .color(color), lineWidth: 0.5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

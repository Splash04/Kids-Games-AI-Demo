//
//  CrystalShapes.swift
//  KidsGamesApp
//
//  Low-poly crystal silhouettes and the 1...3-point cluster built from them. The silhouette, not
//  the color, carries identity, so pieces stay distinguishable without color vision.
//

import SwiftUI

enum CrystalSilhouette: CaseIterable, Hashable, Sendable {
    case spire
    case cube
    case gem

    /// Width divided by height of one crystal point.
    var aspectRatio: CGFloat {
        switch self {
        case .spire: 0.42
        case .cube: 0.87
        case .gem: 1.1
        }
    }

    var facets: [Facet] {
        switch self {
        case .spire: Self.spireFacets
        case .cube: Self.cubeFacets
        case .gem: Self.gemFacets
        }
    }

    private static let spireFacets: [Facet] = [
        Facet(points: [p(0.5, 0), p(0, 0.28), p(0, 1), p(0.5, 1)], shade: .light),
        Facet(points: [p(0.5, 0), p(0.5, 1), p(1, 1), p(1, 0.28)], shade: .mid),
        Facet(points: [p(0, 0.88), p(0.5, 0.96), p(1, 0.88), p(1, 1), p(0, 1)], shade: .dark),
        Facet(points: [p(0.5, 0.04), p(0.12, 0.29), p(0.3, 0.31)], shade: .highlight)
    ]

    private static let cubeFacets: [Facet] = [
        Facet(points: [p(0.5, 0), p(1, 0.25), p(0.5, 0.5), p(0, 0.25)], shade: .light),
        Facet(points: [p(0, 0.25), p(0.5, 0.5), p(0.5, 1), p(0, 0.75)], shade: .mid),
        Facet(points: [p(1, 0.25), p(0.5, 0.5), p(0.5, 1), p(1, 0.75)], shade: .dark),
        Facet(points: [p(0.5, 0.05), p(0.86, 0.23), p(0.78, 0.25), p(0.5, 0.11)], shade: .highlight)
    ]

    /// A cut diamond: flat table on top, pointed culet below — no outline shared with the cube.
    private static let gemFacets: [Facet] = [
        Facet(points: [p(0.25, 0), p(0.75, 0), p(0.7, 0.35), p(0.3, 0.35)], shade: .light),
        Facet(points: [p(0.25, 0), p(0.3, 0.35), p(0, 0.35)], shade: .light),
        Facet(points: [p(0.75, 0), p(1, 0.35), p(0.7, 0.35)], shade: .mid),
        Facet(points: [p(0, 0.35), p(0.3, 0.35), p(0.5, 1)], shade: .mid),
        Facet(points: [p(0.3, 0.35), p(0.7, 0.35), p(0.5, 1)], shade: .light),
        Facet(points: [p(0.7, 0.35), p(1, 0.35), p(0.5, 1)], shade: .dark),
        Facet(points: [p(0.3, 0.04), p(0.5, 0.04), p(0.42, 0.28), p(0.32, 0.28)], shade: .highlight)
    ]

    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
}

/// One to three crystal points in a square frame: a tall center point with shorter side points.
/// Losing strength removes the right point, then the left, lifting and fading each out.
struct CrystalClusterView: View {
    let silhouette: CrystalSilhouette
    let points: Int
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let inset = CGPoint(x: (proxy.size.width - side) / 2, y: (proxy.size.height - side) / 2)
            ZStack(alignment: .topLeading) {
                ForEach(Self.slots(for: points), id: \.self) { slot in
                    let frame = slotFrame(slot, side: side)
                    LowPolyView(facets: silhouette.facets, shading: FacetShading(base: tint))
                        .frame(width: frame.width, height: frame.height)
                        .position(x: inset.x + frame.midX, y: inset.y + frame.midY)
                        .zIndex(slot == 0 ? 1 : 0)
                        .transition(removal(side: side))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .kgGentleAnimation(value: points, reduceMotion: reduceMotion)
        .accessibilityHidden(true)
    }

    /// Slot 0 is the center point, 1 the left, 2 the right.
    static func slots(for points: Int) -> [Int] {
        Array(0..<min(max(points, 0), 3))
    }

    private func slotFrame(_ slot: Int, side: CGFloat) -> CGRect {
        let tall = silhouette == .spire
        let height = side * (slot == 0 ? (tall ? 0.86 : 0.66) : (tall ? 0.62 : 0.48))
        let width = height * silhouette.aspectRatio
        let centerX = side * [0.5, 0.24, 0.76][slot]
        return CGRect(x: centerX - width / 2, y: side * 0.96 - height, width: width, height: height)
    }

    private func removal(side: CGFloat) -> AnyTransition {
        reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: 0.6, anchor: .bottom)).combined(with: .offset(y: -side * 0.08))
    }
}

//
//  ShardBurst.swift
//  KidsGamesApp
//
//  Six small facet shards that drift outward and fade once, when the view appears. Insert one per
//  hit (a fresh identity each time) and remove it after `duration`. Renders nothing under Reduce
//  Motion: the chipped piece's own fade carries the feedback.
//

import SwiftUI

struct ShardBurst: View { // gate:allow snapshots one-shot effect: animates on appear and rests fully transparent, so no stable frame exists
    static let duration: TimeInterval = 0.4
    private static let count = 6
    private static let shard = [CGPoint(x: 0.5, y: 0), CGPoint(x: 1, y: 0.7), CGPoint(x: 0.1, y: 1)]

    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dispersed = false

    var body: some View {
        GeometryReader { proxy in
            let reach = min(proxy.size.width, proxy.size.height) * 0.55
            let shading = FacetShading(base: tint)
            ZStack {
                if !reduceMotion {
                    ForEach(0..<Self.count, id: \.self) { index in
                        let angle = Double(index) / Double(Self.count) * 2 * .pi - .pi / 2
                        FacetPolygon(points: Self.shard)
                            .fill(shading.color(for: index.isMultiple(of: 2) ? .light : .dark))
                            .frame(width: 9, height: 9)
                            .rotationEffect(.degrees(Double(index) * 60 + (dispersed ? 90 : 0)))
                            .offset(x: dispersed ? cos(angle) * reach : 0, y: dispersed ? sin(angle) * reach : 0)
                            .opacity(dispersed ? 0 : 1)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeOut(duration: Self.duration)) { dispersed = true }
        }
    }
}

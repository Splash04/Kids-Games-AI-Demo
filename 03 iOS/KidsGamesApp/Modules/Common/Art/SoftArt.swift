//
//  SoftArt.swift
//  KidsGamesApp
//
//  Shared soft-style pieces in the play palette (.okf/design/game-art.md, soft style): five drawn
//  symbols, a standing collectible and a glossy ball. Every view here is static and decorative; the
//  owning game keeps the accessibility element.
//

import SwiftUI

/// A drawn symbol with its own outline, so two symbols never share a silhouette.
enum SoftSymbol: String, CaseIterable, Sendable {
    case star
    case leaf
    case sun
    case moon
    case drop

    /// Every symbol is authored inside this square; `SoftArt.fitted` scales it to a frame.
    static let design = CGRect(x: -20, y: -20, width: 40, height: 40)
    /// A round stroke in the fill colour softens every corner by half this width.
    private static let softness: CGFloat = 3

    var path: Path {
        switch self {
        case .star: Self.starPath
        case .leaf: Self.leafPath
        case .sun: Self.sunPath
        case .moon: Self.moonPath
        case .drop: Self.dropPath
        }
    }

    /// Draws the symbol in design space: an optional rim behind, then the softened fill.
    func draw(in context: GraphicsContext, fill: GraphicsContext.Shading, rim: Color? = nil, rimWidth: CGFloat = 2) {
        let shape = path
        if let rim {
            let wide = StrokeStyle(lineWidth: Self.softness + rimWidth * 2, lineCap: .round, lineJoin: .round)
            context.stroke(shape, with: .color(rim), style: wide)
        }
        context.fill(shape, with: fill)
        context.stroke(shape, with: fill, style: StrokeStyle(lineWidth: Self.softness, lineCap: .round, lineJoin: .round))
    }

    private static let starPath: Path = {
        let points = (0..<10).map { index -> CGPoint in
            let angle = CGFloat(index) * .pi / 5 - .pi / 2
            let radius: CGFloat = index.isMultiple(of: 2) ? 14.5 : 7.4
            return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius + 1)
        }
        return Path { $0.addLines(points); $0.closeSubpath() }
    }()

    private static let leafPath: Path = {
        var shape = Path()
        shape.move(to: CGPoint(x: -10, y: 13))
        shape.addCurve(to: CGPoint(x: 12, y: -13), control1: CGPoint(x: -19, y: -3), control2: CGPoint(x: -4, y: -14))
        shape.addCurve(to: CGPoint(x: -10, y: 13), control1: CGPoint(x: 15, y: 3), control2: CGPoint(x: 4, y: 14))
        shape.closeSubpath()
        return shape
    }()

    private static let sunPath: Path = {
        var shape = Path(ellipseIn: CGRect(x: -8, y: -8, width: 16, height: 16))
        for index in 0..<8 {
            let angle = CGFloat(index) * .pi / 4
            var ray = Path()
            ray.move(to: CGPoint(x: cos(angle) * 12.5, y: sin(angle) * 12.5))
            ray.addLine(to: CGPoint(x: cos(angle) * 15, y: sin(angle) * 15))
            shape.addPath(ray.strokedPath(StrokeStyle(lineWidth: 1.2, lineCap: .round)))
        }
        return shape
    }()

    /// A crescent: the full disc minus a smaller disc offset up and to the right.
    private static let moonPath = Path(ellipseIn: CGRect(x: -14, y: -14, width: 28, height: 28))
        .subtracting(Path(ellipseIn: CGRect(x: -5, y: -18, width: 25, height: 25)))

    private static let dropPath: Path = {
        var shape = Path()
        shape.move(to: CGPoint(x: 0, y: -15))
        shape.addCurve(to: CGPoint(x: 10, y: 5), control1: CGPoint(x: 4, y: -8), control2: CGPoint(x: 10, y: -1))
        shape.addArc(center: CGPoint(x: 0, y: 5), radius: 10, startAngle: .zero, endAngle: .radians(.pi), clockwise: false)
        shape.addCurve(to: CGPoint(x: 0, y: -15), control1: CGPoint(x: -10, y: -1), control2: CGPoint(x: -4, y: -8))
        shape.closeSubpath()
        return shape
    }()
}

enum SoftArt {
    /// Scales a design rect to fit a frame, centred, so shapes are authored once.
    static func fitted(_ design: CGRect, in size: CGSize) -> CGAffineTransform {
        let scale = min(size.width / design.width, size.height / design.height)
        let dx = (size.width - design.width * scale) / 2 - design.minX * scale
        let dy = (size.height - design.height * scale) / 2 - design.minY * scale
        return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
    }

    /// A small fixed glint, top left. It never moves: a moving highlight is a light change.
    static func glint(in context: GraphicsContext, at point: CGPoint, size: CGFloat, opacity: Double = 0.75) {
        var tilted = context
        tilted.translateBy(x: point.x, y: point.y)
        tilted.rotate(by: .degrees(-32))
        tilted.fill(Path(ellipseIn: CGRect(x: -size / 2, y: -size * 0.3, width: size, height: size * 0.6)),
                    with: .color(.white.opacity(opacity)))
    }
}

/// A free-standing collectible: the symbol in a hue's light-to-base fill with a deep rim and a glint.
struct SoftSymbolView: View {
    let symbol: SoftSymbol
    let hue: KGHue

    var body: some View {
        Canvas { context, size in
            context.concatenate(SoftArt.fitted(SoftSymbol.design, in: size))
            let fill = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [hue.light, hue.base]),
                startPoint: CGPoint(x: 0, y: -16), endPoint: CGPoint(x: 0, y: 16)
            )
            symbol.draw(in: context, fill: fill, rim: hue.deep)
            if symbol != .moon {
                SoftArt.glint(in: context, at: CGPoint(x: -4, y: -5), size: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A glossy ball in one hue, optionally carrying a white symbol. The shading is a fixed gradient.
struct GlossyBallView: View {
    let hue: KGHue
    var symbol: SoftSymbol?

    var body: some View {
        Canvas { context, size in
            context.concatenate(SoftArt.fitted(SoftSymbol.design, in: size))
            let disc = Path(ellipseIn: CGRect(x: -19, y: -19, width: 38, height: 38))
            context.fill(disc, with: .radialGradient(
                Gradient(stops: [
                    .init(color: hue.light, location: 0),
                    .init(color: hue.base, location: 0.55),
                    .init(color: hue.base.kgBlend(hue.deep, by: 0.55), location: 1)
                ]),
                center: CGPoint(x: -6, y: -8), startRadius: 0, endRadius: 30
            ))
            context.stroke(Path(ellipseIn: CGRect(x: -18.5, y: -18.5, width: 37, height: 37)),
                           with: .color(hue.deep), lineWidth: 1)
            if let symbol {
                var inner = context
                inner.scaleBy(x: 0.56, y: 0.56)
                symbol.draw(in: inner, fill: .color(.white), rim: hue.deep, rimWidth: 1.6)
            }
            SoftArt.glint(in: context, at: CGPoint(x: -9, y: -11), size: 11, opacity: 0.6)
            context.fill(Path(ellipseIn: CGRect(x: -15.5, y: -4.5, width: 3, height: 3)), with: .color(.white.opacity(0.6)))
        }
        .accessibilityHidden(true)
    }
}

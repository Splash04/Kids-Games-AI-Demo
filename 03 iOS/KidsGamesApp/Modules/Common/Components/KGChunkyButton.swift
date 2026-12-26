//
//  KGChunkyButton.swift
//  KidsGamesApp
//
//  The tactile surface of the play style: a gradient face standing on a darker lip. A press pushes
//  the face down onto the lip on touch-down (touch-response.md); Reduce Motion swaps the travel for
//  an opacity change. Solid colour, not glass: a child's action must read at a glance.
//

import SwiftUI

/// The face-and-lip surface behind any content, driven by `isPressed` so a snapshot can show it.
struct KGChunkySurface: ViewModifier {
    let hue: KGHue
    let isPressed: Bool
    var isEnabled = true
    let cornerRadius: CGFloat
    let depth: CGFloat
    let reduceMotion: Bool

    static let pressSpring: TimeInterval = 0.3
    static let reducedMotionPressedOpacity: Double = 0.75
    static let disabledContentOpacity: Double = 0.55

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let face = isEnabled ? hue : KGHue.fog
        content
            .opacity(isEnabled ? 1 : Self.disabledContentOpacity)
            .background {
                shape.fill(LinearGradient(colors: [face.light, face.base], startPoint: .top, endPoint: .bottom))
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0)], startPoint: .top, endPoint: .center),
                            lineWidth: 2
                        )
                    }
            }
            .offset(y: isPressed && !reduceMotion ? depth - 1 : 0)
            .background { shape.fill(face.deep).offset(y: depth) }
            .padding(.bottom, depth)
            .opacity(isPressed && reduceMotion ? Self.reducedMotionPressedOpacity : 1)
            .animation(reduceMotion ? nil : .spring(duration: Self.pressSpring), value: isPressed)
            .contentShape(shape)
    }
}

/// A child's primary action. `Button("common.ok") { … }.buttonStyle(.kgChunky(.mint))`.
struct KGChunkyButtonStyle: ButtonStyle {
    /// Nil follows the world's primary hue.
    var hue: KGHue?

    func makeBody(configuration: Configuration) -> some View {
        KGChunkyButtonBody(configuration: configuration, hue: hue)
    }
}

private struct KGChunkyButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let hue: KGHue?

    @Environment(\.kgLayout) private var layout
    @Environment(\.kgWorld) private var world
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .font(.kgHeadline)
            .foregroundStyle(Color.kgText)
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, layout.margin + 4)
            .frame(minWidth: layout.buttonHeight, minHeight: layout.buttonHeight)
            .modifier(KGChunkySurface(
                hue: hue ?? world.primary,
                isPressed: configuration.isPressed,
                isEnabled: isEnabled,
                cornerRadius: layout.cornerRadius,
                depth: layout.lipDepth,
                reduceMotion: reduceMotion
            ))
    }
}

extension ButtonStyle where Self == KGChunkyButtonStyle {
    /// The world's primary hue.
    static var kgChunky: KGChunkyButtonStyle { KGChunkyButtonStyle() }

    static func kgChunky(_ hue: KGHue) -> KGChunkyButtonStyle { KGChunkyButtonStyle(hue: hue) }
}

//
//  GameChromeLayout.swift
//  KidsGamesApp
//
//  Pure choice of a game screen's chrome (KG-031): a header row in tall layouts, the back button
//  in the leading safe-area gutter in short ones, or a reserved leading column when a short layout
//  has no usable gutter. Driven by size and insets only, never by device or orientation.
//  See .okf/design/screen-orientation.md rule 11.
//

import SwiftUI

enum GameChromeLayout: Equatable {
    /// Tall layouts: a header row of this height holds the back button and the title.
    case header(height: CGFloat)
    /// The back button's centre, in the full-window coordinate space, inside the leading inset.
    case gutter(center: CGPoint)
    /// A short layout without a usable leading inset: a leading column of this width.
    case column(width: CGFloat)

    /// A 44 pt button plus 4 pt above and below.
    static let headerHeight: CGFloat = 52
    /// Below this safe height the layout is "short".
    static let shortHeight: CGFloat = 500
    static let buttonSize: CGFloat = DesignMetrics.minTouchTarget
    /// A leading inset this wide holds the button.
    static let minimumGutter: CGFloat = 52
    static let columnWidth: CGFloat = 60
    /// Space kept between the button and the window's top edge or the safe area's top.
    static let buttonInset: CGFloat = 8

    /// `size` is the full window, including its safe areas; `safeArea` is that window's insets.
    static func make(size: CGSize, safeArea: EdgeInsets) -> GameChromeLayout {
        if size.height - safeArea.top - safeArea.bottom >= shortHeight {
            return .header(height: headerHeight)
        }
        if safeArea.leading >= minimumGutter {
            let x = max(safeArea.leading / 2, buttonSize / 2 + 4)
            return .gutter(center: CGPoint(x: x, y: safeArea.top + buttonInset + buttonSize / 2))
        }
        return .column(width: columnWidth)
    }

    /// The button's frame in the full-window space, or nil when the style places it elsewhere.
    var gutterButtonFrame: CGRect? {
        guard case let .gutter(center) = self else { return nil }
        let side = Self.buttonSize
        return CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }
}

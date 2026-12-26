//
//  GameGridLayout.swift
//  KidsGamesApp
//
//  Pure menu grid sizing (KG-028): picks the column count and tile height from the
//  area the grid is given, so every game fits without scrolling in both orientations.
//  See .okf/design/screen-orientation.md.
//

import CoreGraphics

struct GameGridLayout: Equatable {
    let columns: Int
    /// Width is the column width; height is the chosen tile height.
    let tileSize: CGSize
    let iconSize: CGFloat
    let isCompact: Bool
    let scrolls: Bool

    static let spacing: CGFloat = DesignMetrics.spacing
    static let minimumTileHeight: CGFloat = 104
    static let maximumTileHeight: CGFloat = 280
    /// Tile width divided by tile height. Slightly taller than wide, so a play-style card keeps
    /// room for its art above a two-line name on a narrow iPhone column.
    static let preferredAspect: CGFloat = 0.9
    static let scrollingTileWidth: CGFloat = 150
    static let scrollingTileHeight: CGFloat = 150

    private static let tieTolerance: CGFloat = 0.5
    private static let compactHeight: CGFloat = 140

    /// `available` is the grid's own area: the space under the header, outer padding removed.
    static func make(count: Int, available: CGSize) -> GameGridLayout {
        guard count > 0, available.width > 0, available.height > 0 else {
            return GameGridLayout(columns: 1, tileSize: CGSize(width: max(available.width, 0), height: 0), height: 0, scrolls: false)
        }

        var best: Candidate?
        for columns in 1...count {
            let rows = (count + columns - 1) / columns
            let columnWidth = (available.width - CGFloat(columns - 1) * spacing) / CGFloat(columns)
            let rowHeight = (available.height - CGFloat(rows - 1) * spacing) / CGFloat(rows)
            let height = min(columnWidth / preferredAspect, rowHeight, maximumTileHeight)
            guard height >= minimumTileHeight else { continue }
            let candidate = Candidate(columns: columns, width: columnWidth, height: height, empty: columns * rows - count)
            guard let current = best else {
                best = candidate
                continue
            }
            let isTie = abs(candidate.height - current.height) <= tieTolerance
            // Equal tiles: fewer empty cells, then the arrangement that follows the area's own
            // shape: more columns when it is wider than tall, fewer when it is taller than wide.
            let prefersMoreColumns = available.width >= available.height
            let wins = candidate.empty < current.empty
                || (candidate.empty == current.empty
                    && (prefersMoreColumns ? candidate.columns > current.columns : candidate.columns < current.columns))
            if candidate.height > current.height + tieTolerance || (isTie && wins) {
                best = candidate
            }
        }

        if let best {
            return GameGridLayout(
                columns: best.columns,
                tileSize: CGSize(width: best.width, height: best.height),
                height: best.height,
                scrolls: false
            )
        }

        let columns = max(1, Int((available.width + spacing) / (scrollingTileWidth + spacing)))
        let width = (available.width - CGFloat(columns - 1) * spacing) / CGFloat(columns)
        return GameGridLayout(
            columns: columns,
            tileSize: CGSize(width: width, height: scrollingTileHeight),
            height: scrollingTileHeight,
            scrolls: true
        )
    }

    private struct Candidate {
        let columns: Int
        let width: CGFloat
        let height: CGFloat
        let empty: Int
    }

    private init(columns: Int, tileSize: CGSize, height: CGFloat, scrolls: Bool) {
        self.columns = columns
        self.tileSize = tileSize
        self.iconSize = min(max(height * 0.36, 32), 96)
        self.isCompact = height < Self.compactHeight
        self.scrolls = scrolls
    }
}

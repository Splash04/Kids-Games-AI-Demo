//
//  GameChromeLayoutTests.swift
//  KidsGamesAppTests
//
//  The game screen's chrome across the screen-orientation size matrix (KG-031): which style it
//  picks, and that the back button never lands on playable content.
//

@testable import KidsGamesApp
import SwiftUI
import Testing

struct GameChromeLayoutTests {
    private struct Device {
        let name: String
        let size: CGSize
        let safeArea: EdgeInsets
        let expected: GameChromeLayout
    }

    private static func insets(_ top: CGFloat, _ leading: CGFloat, _ bottom: CGFloat, _ trailing: CGFloat) -> EdgeInsets {
        EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing)
    }

    private static let devices: [Device] = [
        Device(name: "iPhone 17 Pro portrait", size: CGSize(width: 402, height: 874),
               safeArea: insets(62, 0, 34, 0), expected: .header(height: 52)),
        Device(name: "iPhone 17 Pro landscape", size: CGSize(width: 874, height: 402),
               safeArea: insets(0, 62, 21, 62), expected: .gutter(center: CGPoint(x: 31, y: 30))),
        Device(name: "iPhone SE portrait", size: CGSize(width: 375, height: 667),
               safeArea: insets(20, 0, 0, 0), expected: .header(height: 52)),
        Device(name: "iPhone SE landscape", size: CGSize(width: 667, height: 375),
               safeArea: insets(0, 0, 0, 0), expected: .column(width: 60)),
        Device(name: "iPad 11 portrait", size: CGSize(width: 820, height: 1180),
               safeArea: insets(24, 0, 20, 0), expected: .header(height: 52)),
        Device(name: "iPad 11 landscape", size: CGSize(width: 1180, height: 820),
               safeArea: insets(24, 0, 20, 0), expected: .header(height: 52)),
        Device(name: "iPad 13 landscape", size: CGSize(width: 1376, height: 1032),
               safeArea: insets(24, 0, 20, 0), expected: .header(height: 52))
    ]

    @Test func everyDeviceGetsTheExpectedChrome() {
        for device in Self.devices {
            let chrome = GameChromeLayout.make(size: device.size, safeArea: device.safeArea)
            #expect(chrome == device.expected, "\(device.name)")
        }
    }

    @Test func theGutterButtonStaysInsideTheWindowAndLeftOfTheSafeContent() {
        for device in Self.devices {
            let chrome = GameChromeLayout.make(size: device.size, safeArea: device.safeArea)
            guard let frame = chrome.gutterButtonFrame else { continue }
            let window = CGRect(origin: .zero, size: device.size)
            let content = CGRect(
                x: device.safeArea.leading,
                y: device.safeArea.top,
                width: device.size.width - device.safeArea.leading - device.safeArea.trailing,
                height: device.size.height - device.safeArea.top - device.safeArea.bottom
            )
            #expect(window.contains(frame), "\(device.name)")
            #expect(!frame.intersects(content), "\(device.name)")
            #expect(frame.width >= DesignMetrics.minTouchTarget && frame.height >= DesignMetrics.minTouchTarget, "\(device.name)")
        }
    }

    @Test func aNarrowGutterIsNotUsedAndNeverHoldsAClippedButton() {
        let size = CGSize(width: 667, height: 375)
        for leading in stride(from: CGFloat(0), through: 80, by: 4) {
            let chrome = GameChromeLayout.make(size: size, safeArea: Self.insets(0, leading, 0, leading))
            if let frame = chrome.gutterButtonFrame {
                #expect(leading >= GameChromeLayout.minimumGutter, "leading \(leading)")
                #expect(frame.minX >= 0 && frame.maxX <= leading, "leading \(leading)")
            } else {
                #expect(chrome == .column(width: GameChromeLayout.columnWidth), "leading \(leading)")
            }
        }
    }

    @Test func theColumnHoldsTheButtonWithRoomToSpare() {
        let chrome = GameChromeLayout.make(size: CGSize(width: 667, height: 375), safeArea: Self.insets(0, 0, 0, 0))
        guard case let .column(width) = chrome else {
            Issue.record("expected a column, got \(chrome)")
            return
        }
        #expect(width >= GameChromeLayout.buttonSize + 8)
    }

    @Test func theHeaderHoldsTheButtonAndTheBoundaryIsInclusive() {
        #expect(GameChromeLayout.headerHeight >= GameChromeLayout.buttonSize + 8)
        let size = CGSize(width: 800, height: 500)
        #expect(GameChromeLayout.make(size: size, safeArea: Self.insets(0, 0, 0, 0)) == .header(height: 52))
        #expect(GameChromeLayout.make(size: size, safeArea: Self.insets(0, 0, 1, 0)) == .column(width: 60))
    }
}

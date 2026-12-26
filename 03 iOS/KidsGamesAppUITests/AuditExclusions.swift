//
//  AuditExclusions.swift
//  KidsGamesAppUITests
//
//  The one table of accessibility-audit issues the smoke run accepts (KG-035). Anything the audit
//  reports that no row matches fails the run, naming the device, the orientation and the game.
//
//  A row needs a concrete reason: what the element is and why it cannot or should not pass. "Flaky"
//  and "later" are not reasons. A row matches one audit type and one element, by identifier or by a
//  label fragment, so it can never hide a whole category. Adding a row is a reviewed change; list it
//  in the pull request.
//

import XCTest

@MainActor struct AuditExclusion {
    let type: XCUIAccessibilityAuditType
    /// The element's accessibility identifier, matched exactly.
    var identifier: String?
    /// The start of the element's accessibility identifier.
    var identifierPrefix: String?
    /// A fragment of the element's label, matched case-insensitively. The smoke run pins English.
    var labelContains: String?
    /// Matches only an element no wider than this, in points: it tells a deliberately tiny element
    /// apart from a visible one that shares its identifier.
    var maxWidth: CGFloat?
    let reason: String

    /// A row must name an identifier or a label; every one it names must match.
    @MainActor func covers(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        guard issue.auditType == type, let element = issue.element else { return false }
        guard identifier != nil || identifierPrefix != nil || labelContains != nil else { return false }
        if let identifier, element.identifier != identifier { return false }
        if let identifierPrefix, !element.identifier.hasPrefix(identifierPrefix) { return false }
        if let labelContains, !element.label.localizedCaseInsensitiveContains(labelContains) { return false }
        if let maxWidth, element.frame.width > maxWidth { return false }
        return true
    }
}

@MainActor enum AuditExclusions {
    /// Every row is a finding the smoke run reports and the audit would otherwise fail on. Each needs a
    /// layout or design change, which is its own ticket (KG-035 changes no visuals).
    static let all: [AuditExclusion] = [
        AuditExclusion(
            type: .textClipped, identifierPrefix: "game.screen.", maxWidth: 2,
            reason: "The invisible 1 pt VoiceOver title (GameHostView.accessibleTitle) in short layouts is clipped to 1 pt on purpose: it draws nothing and exists only to name the screen. The visible header title, which shares the identifier, is wider and never matches this row (KG-042)."
        ),
        AuditExclusion(
            type: .dynamicType, identifierPrefix: "game.screen.",
            reason: "The same invisible 1 pt VoiceOver title (GameHostView.accessibleTitle) in short layouts: it draws nothing at any font size, so the audit's Dynamic Type check has nothing to scale. Seen on iPhone SE landscape."
        ),
        AuditExclusion(
            type: .contrast, identifierPrefix: "game.screen.",
            reason: "In short layouts (landscape phones) the game name is the deliberately invisible 1 pt clear Text that gives VoiceOver a title (GameHostView.accessibleTitle). It draws nothing, so it has no contrast to measure."
        ),
    ]

    static func reason(covering issue: XCUIAccessibilityAuditIssue) -> String? {
        all.first { $0.covers(issue) }?.reason
    }
}

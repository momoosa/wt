//
//  SpotlightIndex.swift
//  Momentum — v2 design
//
//  Puts goals in iPhone search. Tapping one opens it.
//

import AppIntents
import CoreSpotlight
import MomentumKit
import UniformTypeIdentifiers

enum SpotlightIndex {
    private static let domain = "com.moosa.momentum.goals"
    @MainActor private static var last: [Entry] = []

    struct Entry: Equatable {
        var id: String
        var title: String
        var detail: String
        var keywords: [String]
    }

    @MainActor
    static func entries(for goals: [Goal], moments: [Moment]? = nil) -> [Entry] {
        let moments = moments ?? MomentStore.shared.moments
        return goals.filter { $0.status == .active }.map { goal in
            let theme = goal.glowTheme.displayName
            let momentTheme = goal.glowTheme.momentTheme
            let momentNames = moments.filter { $0.isEnabled && $0.includes(goalID: goal.id, theme: momentTheme) }.map(\.name)
            // Cheap enough to work out on every redraw of ContentView.
            let detail = momentNames.isEmpty ? "\(theme) goal" : "\(theme) goal · when \(momentNames.prefix(2).joined(separator: " or "))"
            return Entry(id: goal.id.uuidString, title: goal.title, detail: detail,
                         keywords: [theme, "goal", "Momentum"] + (goal.primaryTag.map { [$0.title] } ?? [])
                            + momentNames + GoalEntity.spokenVariants(of: goal.title))
        }
    }

    /// Replaces what's indexed, so renamed, archived and deleted goals drop out.
    @MainActor
    static func update(_ goals: [Goal]) {
        let entries = entries(for: goals)
        guard entries != last, CSSearchableIndex.isIndexingAvailable() else { return }
        last = entries
        let byID = Dictionary(goals.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
        let items = entries.map { entry in
            let attributes = CSSearchableItemAttributeSet(contentType: .content)
            attributes.title = entry.title
            attributes.contentDescription = entry.detail
            attributes.keywords = entry.keywords
            // Ties the result to the goal Siri and Shortcuts know, so "Start" shows with it.
            if let goal = byID[entry.id] { attributes.associateAppEntity(GoalEntity(from: goal), priority: 1) }
            let item = CSSearchableItem(uniqueIdentifier: entry.id, domainIdentifier: domain, attributeSet: attributes)
            item.expirationDate = .distantFuture
            return item
        }
        Task.detached {
            let index = CSSearchableIndex.default()
            try? await index.deleteSearchableItems(withDomainIdentifiers: [domain])
            try? await index.indexSearchableItems(items)
        }
    }
}

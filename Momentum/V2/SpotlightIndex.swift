//
//  SpotlightIndex.swift
//  Momentum — v2 design
//
//  Puts goals in iPhone search. Tapping one opens it.
//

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
    static func entries(for goals: [Goal]) -> [Entry] {
        goals.filter { $0.status == .active }.map { goal in
            let theme = goal.glowTheme.displayName
            return Entry(id: goal.id.uuidString, title: goal.title, detail: "\(theme) goal",
                         keywords: [theme, "goal", "Momentum"] + (goal.primaryTag.map { [$0.title] } ?? []))
        }
    }

    /// Replaces what's indexed, so renamed, archived and deleted goals drop out.
    @MainActor
    static func update(_ goals: [Goal]) {
        let entries = entries(for: goals)
        guard entries != last, CSSearchableIndex.isIndexingAvailable() else { return }
        last = entries
        let items = entries.map { entry in
            let attributes = CSSearchableItemAttributeSet(contentType: .content)
            attributes.title = entry.title
            attributes.contentDescription = entry.detail
            attributes.keywords = entry.keywords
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

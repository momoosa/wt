//
//  GoalEntity.swift
//  Momentum
//
//  Created by Assistant on 07/03/2026.
//

import Foundation
import AppIntents
import MomentumKit
import SwiftData

/// Entity representation of a Goal for App Intents
struct GoalEntity: AppEntity, IndexedEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Goal")
    static var defaultQuery = GoalEntityQuery()
    
    var id: String
    var title: String
    var iconName: String?
    var unifiedWeeklyTarget: Double
    var isActive: Bool
    
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: isActive ? "Active" : "Inactive",
            image: iconName.map { .init(systemName: $0) },
            synonyms: Self.spokenVariants(of: title).map { "\($0)" }
        )
    }
    
    /// Other ways to say a goal's name, so "start my meditation" finds "Meditate"
    /// and "start running" finds "Run".
    static func spokenVariants(of title: String) -> [String] {
        let t = title.trimmingCharacters(in: .whitespaces)
        guard let last = t.split(separator: " ").last.map(String.init), last.count >= 3 else { return [] }
        let head = t.dropLast(last.count)
        let lower = last.lowercased()
        var words: [String] = []
        if lower.hasSuffix("ate") { words += [String(last.dropLast()) + "ion", String(last.dropLast()) + "ing"] }       // meditate → meditation, meditating
        else if lower.hasSuffix("ation") { words += [String(last.dropLast(3)) + "e"] }               // meditation → meditate
        else if lower.hasSuffix("ing") { words += [String(last.dropLast(3))] }                       // reading → read
        else if lower.hasSuffix("e") { words += [String(last.dropLast()) + "ing"] }                  // write → writing
        else if !lower.hasSuffix("s") {                                                              // read → reading
            // Short consonant-vowel-consonant words double the last letter: run → running.
            let c = Array(lower), vowels = Set("aeiou")
            let cvc = c.count <= 4 && !vowels.contains(c[c.count - 3]) && vowels.contains(c[c.count - 2])
                && !vowels.contains(c[c.count - 1]) && !"wxy".contains(c[c.count - 1])
            words += [last + (cvc ? String(last.last!) : "") + "ing"]
        }
        return words.map { String(head) + $0 }.filter { $0.lowercased() != t.lowercased() }
    }

    /// Initialize from a Goal model
    init(from goal: Goal) {
        self.id = goal.id.uuidString
        self.title = goal.title
        self.iconName = goal.iconName
        self.unifiedWeeklyTarget = goal.unifiedWeeklyTarget
        self.isActive = goal.status == .active
    }
}

/// Query provider for goals
struct GoalEntityQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [GoalEntity] {
        let container = try createSharedModelContainer()
        let context = ModelContext(container)
        
        let descriptor = FetchDescriptor<Goal>()
        let goals = try context.fetch(descriptor)
        
        return goals
            .filter { identifiers.contains($0.id.uuidString) }
            .map { GoalEntity(from: $0) }
    }
    
    @MainActor
    func suggestedEntities() async throws -> [GoalEntity] {
        let container = try createSharedModelContainer()
        let context = ModelContext(container)
        
        let descriptor = FetchDescriptor<Goal>()
        let goals = try context.fetch(descriptor)
        
        // Every active goal: Siri learns spoken goal names from this list.
        return goals
            .filter { $0.status == .active }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            .map { GoalEntity(from: $0) }
    }
    
    @MainActor
    func defaultResult() async -> GoalEntity? {
        let container = try? createSharedModelContainer()
        guard let container = container else { return nil }
        let context = ModelContext(container)
        
        let descriptor = FetchDescriptor<Goal>()
        let goals = try? context.fetch(descriptor)
        return goals?.first(where: { $0.status == .active }).map { GoalEntity(from: $0) }
    }
}

/// String query for finding goals by name
extension GoalEntityQuery: EntityStringQuery {
    @MainActor
    func entities(matching string: String) async throws -> [GoalEntity] {
        let container = try createSharedModelContainer()
        let context = ModelContext(container)
        
        let descriptor = FetchDescriptor<Goal>()
        let goals = try context.fetch(descriptor)
        return goals
            .filter { $0.status == .active && Self.matches(string, $0.title) }
            .map { GoalEntity(from: $0) }
    }

    /// "meditation" finds "Meditate", "my reading" finds "Reading": either contains the
    /// other, or they share a word start of 5+ letters, or a spoken variant matches.
    nonisolated static func matches(_ said: String, _ title: String) -> Bool {
        let s = said.lowercased().replacingOccurrences(of: "my ", with: "").trimmingCharacters(in: .whitespaces)
        let t = title.lowercased()
        guard !s.isEmpty else { return false }
        if t.contains(s) || s.contains(t) { return true }
        if GoalEntity.spokenVariants(of: title).contains(where: { $0.lowercased() == s }) { return true }
        let saidWords = s.split(separator: " "), titleWords = t.split(separator: " ")
        return saidWords.contains { a in titleWords.contains { b in
            let n = zip(a, b).prefix { $0 == $1 }.count
            return n >= 5 || (n >= 4 && n == min(a.count, b.count))
        } }
    }
}

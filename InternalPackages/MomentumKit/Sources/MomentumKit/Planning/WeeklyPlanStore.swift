//
//  WeeklyPlanStore.swift
//  MomentumKit
//
//  Persists the WeeklyPlan as JSON in the shared App Group container so the app
//  writes it and both the app and the widget can read it. Deliberately file-based
//  (not SwiftData) to keep the cross-process artifact simple and writer-owned.
//

import Foundation

public struct WeeklyPlanStore {
    public static let appGroupID = "group.com.moosa.momentum.ios"
    private static let fileName = "weekly_plan.json"

    private let appGroupID: String

    public init(appGroupID: String = WeeklyPlanStore.appGroupID) {
        self.appGroupID = appGroupID
    }

    private var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(Self.fileName)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// The stored plan, or nil if none exists / it fails to decode.
    public func load() -> WeeklyPlan? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? Self.decoder.decode(WeeklyPlan.self, from: data)
    }

    @discardableResult
    public func save(_ plan: WeeklyPlan) -> Bool {
        guard let url = fileURL, let data = try? Self.encoder.encode(plan) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

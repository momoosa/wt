//
//  SharedModelContainer.swift
//  MomentumKit
//
//  One container per process for the shared app group database. Opening a second
//  iCloud-synced container on the same file (as Siri lookups and Live Activity buttons
//  used to, on every call) can crash a later save while SwiftData merges history.
//  The app registers its own container at launch; extensions build one once, without
//  iCloud (only the app syncs), and keep it.
//

import Foundation
import SwiftData

public enum SharedModelContainer {
    public static let appGroup = "group.com.moosa.momentum.ios"

    private static let lock = NSLock()
    nonisolated(unsafe) private static var container: ModelContainer?

    public static var storeURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("default.store")
    }

    /// The app's own container, at launch.
    public static func use(_ container: ModelContainer) {
        lock.withLock { Self.container = container }
    }

    /// The registered container, or the one `make` builds (kept for next time).
    public static func get(orMake make: () throws -> ModelContainer) throws -> ModelContainer {
        try lock.withLock {
            if let container { return container }
            let made = try make()
            container = made
            return made
        }
    }

    /// For code outside the app (widgets, Live Activity buttons): the registered container
    /// when running in the app, otherwise the shared store opened without iCloud sync.
    public static func local(_ schema: Schema) throws -> ModelContainer {
        try get {
            guard let url = storeURL else { throw CocoaError(.fileNoSuchFile) }
            return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)])
        }
    }
}

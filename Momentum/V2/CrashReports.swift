//
//  CrashReports.swift
//  Momentum — v2 design
//
//  Keeps the crash and hang reports iOS hands over through MetricKit, so a crash on
//  the phone can be diagnosed later, error message included (the .ips files in
//  Settings don't carry an Objective-C exception's reason). Stored on the device only;
//  shared from Me → Crash reports when someone chooses to.
//

import Foundation
import MetricKit
import MomentumKit
import OSLog

@MainActor
@Observable
final class CrashReports {
    static let shared = CrashReports()
    static let keep = 20

    private(set) var files: [URL] = []

    private let log = Logger(subsystem: "com.moosa.momentum", category: "CrashReports")
    private var task: Task<Void, Never>?
    private var legacy: LegacySubscriber?
    private var modern: AnyObject?

    private init() { files = Self.list() }

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Diagnostics", isDirectory: true)
    }

    /// Once, at launch.
    func start() {
        guard task == nil, legacy == nil else { return }
        if #available(iOS 27.0, *) {
            let manager = MetricManager()
            modern = manager
            task = Task { [weak self] in
                for await report in manager.diagnosticReports {
                    guard let data = try? JSONEncoder().encode(report) else { continue }
                    self?.save(data, kind: Self.kind(of: report.result))
                }
            }
        } else {
            let subscriber = LegacySubscriber { [weak self] payloads in
                Task { @MainActor in
                    for payload in payloads { self?.save(payload.jsonRepresentation(), kind: "diagnostic") }
                }
            }
            legacy = subscriber
            MXMetricManager.shared.add(subscriber)
            for payload in MXMetricManager.shared.pastDiagnosticPayloads {
                save(payload.jsonRepresentation(), kind: "diagnostic")
            }
        }
    }

    @available(iOS 27.0, *)
    private static func kind(of result: DiagnosticResult) -> String {
        switch result {
        case .crash: "crash"
        case .hang: "hang"
        case .cpuException: "cpu"
        case .diskWriteException: "disk-writes"
        case .appLaunch: "launch"
        case .memoryException: "memory"
        @unknown default: "diagnostic"
        }
    }

    /// Writes the report as it came, then keeps the newest `keep`.
    func save(_ data: Data, kind: String, now: Date = .now) {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let stamp = now.formatted(.iso8601.year().month().day().dateSeparator(.dash).time(includingFractionalSeconds: false).timeSeparator(.omitted))
            let name = "\(stamp)-\(kind)-\(UUID().uuidString.prefix(4)).json"
            try data.write(to: Self.folder.appendingPathComponent(name), options: .atomic)
        } catch {
            log.error("Couldn't save a diagnostic report: \(error.localizedDescription)")
        }
        for old in Self.list().dropFirst(Self.keep) { try? fm.removeItem(at: old) }
        files = Self.list()
    }

    func deleteAll() {
        for file in Self.list() { try? FileManager.default.removeItem(at: file) }
        files = []
    }

    /// Newest first.
    private static func list() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}

/// iOS 26: MetricKit's older delegate API.
private final class LegacySubscriber: NSObject, MXMetricManagerSubscriber {
    let onDiagnostics: ([MXDiagnosticPayload]) -> Void
    init(onDiagnostics: @escaping ([MXDiagnosticPayload]) -> Void) { self.onDiagnostics = onDiagnostics }
    func didReceive(_ payloads: [MXDiagnosticPayload]) { onDiagnostics(payloads) }
}

import SwiftUI

/// Me → Crash reports: what's saved, to share (with a developer) or delete.
struct CrashReportsView: View {
    @State private var reports = CrashReports.shared
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                ForEach(reports.files, id: \.self) { file in
                    ShareLink(item: file) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title(of: file)).font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                            Text(file.lastPathComponent).font(Glow.body(11.5)).foregroundStyle(Glow.inkSoft)
                        }
                    }
                }
            } footer: {
                Text("iOS hands these over when Momentum crashes or hangs, sometimes a day later. They stay on this phone unless you share one. They describe the app's code, not your goals.")
            }
            Section {
                ShareLink("Share all", items: reports.files)
                Button("Delete all", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle("Crash reports")
        .confirmationDialog("Delete all crash reports?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { reports.deleteAll() }
        }
    }

    /// "Crash · 24 Dec, 08:09" from the file name.
    private func title(of file: URL) -> String {
        let parts = file.deletingPathExtension().lastPathComponent.split(separator: "-")
        let kind = parts.count >= 5 ? String(parts[parts.count - 2]) : "report"
        let date = (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate)
            .map { $0.formatted(.dateTime.day().month(.abbreviated).hour().minute()) } ?? ""
        return [kind.capitalized, date].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

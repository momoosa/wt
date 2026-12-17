//
//  WidgetTodaySnapshot.swift
//  MomentumKit
//
//  What v2 Today shows, in order, written by the app to the App Group so the widget
//  can mirror it: each open goal's theme, glyph and today line, plus every goal's
//  theme so the widget colours days the app hasn't ranked yet.
//

import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

public struct WidgetTodaySnapshot: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var goalID: String
        public var sessionID: String
        public var title: String
        public var theme: String
        public var symbol: String
        /// "12 of 20 min today", "2 of 3 this week".
        public var line: String
        public var fraction: Double
        public var isTick: Bool
        public var isBehind: Bool
        /// True for the top spots (fits now); false for "Later".
        public var fitsNow: Bool
        /// The deadline the user gave it ("Finish by").
        public var finishBy: Date?

        public init(goalID: String, sessionID: String, title: String, theme: String, symbol: String,
                    line: String, fraction: Double, isTick: Bool, isBehind: Bool, fitsNow: Bool,
                    finishBy: Date? = nil) {
            self.goalID = goalID
            self.sessionID = sessionID
            self.title = title
            self.theme = theme
            self.symbol = symbol
            self.line = line
            self.fraction = fraction
            self.isTick = isTick
            self.isBehind = isBehind
            self.fitsNow = fitsNow
            self.finishBy = finishBy
        }
    }

    public struct Style: Codable, Equatable, Sendable {
        public var theme: String
        public var symbol: String
        public init(theme: String, symbol: String) {
            self.theme = theme
            self.symbol = symbol
        }
    }

    public var dayID: String
    /// Open goals, Today's order.
    public var items: [Item]
    /// Goal ID → style, for every goal on Today (done ones too).
    public var styles: [String: Style]
    public var doneCount: Int

    public init(dayID: String, items: [Item], styles: [String: Style], doneCount: Int) {
        self.dayID = dayID
        self.items = items
        self.styles = styles
        self.doneCount = doneCount
    }

    private static let key = "WidgetTodayV1"
    private static let appGroup = "group.com.moosa.momentum.ios"

    /// Sorted keys, so the same snapshot always encodes to the same bytes.
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        return e
    }()

    public static func load() -> WidgetTodaySnapshot? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetTodaySnapshot.self, from: data)
    }

    /// Writes only when something changed, then asks the widget to reload.
    public func publish() {
        guard let defaults = UserDefaults(suiteName: Self.appGroup),
              let data = try? Self.encoder.encode(self),
              defaults.data(forKey: Self.key) != data else { return }
        defaults.set(data, forKey: Self.key)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "MomentumWidget")
        SessionControl.reload()
        #endif
    }
}

//
//  MomentumWidgetControl.swift
//  MomentumWidget
//
//  Control Center, Lock Screen and Action button: start Today's top pick, or stop the
//  session that's running.
//

import AppIntents
import SwiftUI
import WidgetKit
import MomentumKit

struct MomentumWidgetControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: SessionControl.kind, provider: Provider()) { value in
            ControlWidgetToggle(value.title, isOn: value.isRunning, action: SessionControlIntent()) { isRunning in
                Label(isRunning ? "Running" : "Start", systemImage: isRunning ? "stop.fill" : "play.fill")
            }
        }
        .displayName("Session")
        .description("Starts your top goal, or stops the session that's running.")
    }

    struct Value {
        var isRunning: Bool
        var title: String
    }

    struct Provider: ControlValueProvider {
        var previewValue: Value { Value(isRunning: false, title: "Top goal") }

        func currentValue() async throws -> Value {
            let items = WidgetTodaySnapshot.load()?.items ?? []
            if let running = SessionTimerStore()?.currentSessionID {
                return Value(isRunning: true, title: items.first { $0.sessionID == running }?.title ?? "Session")
            }
            return Value(isRunning: false, title: items.first { !$0.isTick }?.title ?? "Session")
        }
    }
}

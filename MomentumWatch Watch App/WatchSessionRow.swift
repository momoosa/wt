//
//  WatchSessionRow.swift
//  MomentumWatch Watch App
//
//  Created by Mo Moosa on 02/03/2026.
//

import SwiftUI
import MomentumKit
import WatchKit

struct WatchSessionRow: View {
    let item: WidgetTodaySnapshot.Item
    let isHero: Bool

    private var theme: GlowTheme { GlowTheme(rawValue: item.theme) ?? .side }

    var body: some View {
        Button(action: act) {
            if isHero { hero } else { row }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(item.line)")
        .accessibilityHint(item.isTick ? "Marks it done" : "Starts the timer")
        .accessibilityAddTraits(.isButton)
        .swipeActions(edge: .leading) {
            if !item.isTick {
                logButton(5)
                logButton(15)
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("BEST RIGHT NOW").font(Glow.label(10)).tracking(1)
            Text(item.title).font(Glow.heading(19)).lineLimit(2).minimumScaleFactor(0.8)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.line).font(Glow.body(12, weight: .bold)).lineLimit(2)
                    ProgressView(value: min(max(item.fraction, 0), 1)).tint(theme.ink)
                }
                glyph.foregroundStyle(theme.stops[0]).frame(width: 36, height: 36).background(theme.ink, in: Circle())
            }
        }
        .foregroundStyle(theme.ink)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var row: some View {
        HStack(spacing: 9) {
            Image(systemName: item.symbol)
                .font(.system(size: 14, weight: .bold)).foregroundStyle(theme.accent)
                .frame(width: 30, height: 30)
                .background(theme.tint, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(Glow.heading(14)).foregroundStyle(Glow.ink).lineLimit(2)
                Text(item.isBehind ? "Catch up · \(item.line)" : item.line)
                    .font(Glow.body(11.5)).foregroundStyle(Glow.inkSoft).lineLimit(1)
            }
            Spacer(minLength: 0)
            glyph.foregroundStyle(theme.ink).frame(width: 28, height: 28).background(theme.gradient, in: Circle())
        }
        .padding(10)
        .background(Glow.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var glyph: some View {
        Image(systemName: item.isTick ? "checkmark" : "play.fill").font(.system(size: 13, weight: .black))
    }

    private func logButton(_ minutes: Int) -> some View {
        Button("+\(minutes)") {
            WKInterfaceDevice.current().play(.success)
            WatchConnectivityManager.shared.send(.log, sessionID: item.sessionID, minutes: minutes)
        }
        .tint(theme.stops[1])
        .accessibilityLabel("Add \(minutes) minutes")
    }

    private func act() {
        WKInterfaceDevice.current().play(item.isTick ? .success : .start)
        WatchConnectivityManager.shared.send(item.isTick ? .tick : .start, sessionID: item.sessionID)
    }
}

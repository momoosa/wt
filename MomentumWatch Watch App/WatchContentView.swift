//
//  WatchContentView.swift
//  MomentumWatch Watch App
//
//  Created by Mo Moosa on 02/03/2026.
//
//  Today on the wrist: the running session, the top pick as a gradient card, then the
//  rest in the same order as the iPhone.
//

import SwiftUI
import MomentumKit

struct WatchContentView: View {
    @State private var connection = WatchConnectivityManager.shared

    var body: some View {
        TimelineView(.everyMinute) { context in
            let today = connection.state?.today
            // Yesterday's list would start the wrong sessions.
            let items = today?.dayID == context.date.yearMonthDayID(with: .current) ? today?.items ?? [] : []
            let timer = connection.state?.timer
            let open = items.filter { $0.sessionID != timer?.sessionID }
            let now = open.filter(\.fitsNow), later = open.filter { !$0.fitsNow }

            NavigationStack {
                List {
                    if let notice = connection.notice {
                        Text(notice).font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                            .listRowBackground(Color.clear)
                    }
                    if let timer { WatchActiveSessionView(timer: timer).watchCard() }
                    ForEach(Array(now.enumerated()), id: \.element.sessionID) { index, item in
                        WatchSessionRow(item: item, isHero: index == 0 && timer == nil).watchCard()
                    }
                    if !later.isEmpty {
                        Text("LATER").font(Glow.label(11)).tracking(1.2).foregroundStyle(Glow.inkSoft)
                            .listRowBackground(Color.clear)
                        ForEach(later, id: \.sessionID) { WatchSessionRow(item: $0, isHero: false).watchCard() }
                    }
                    if items.isEmpty && timer == nil { empty(hasData: today != nil) }
                    if let done = today?.doneCount, done > 0, !items.isEmpty {
                        Text("\(done) done today").font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.clear)
                    }
                }
                .navigationTitle("Today")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func empty(hasData: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: hasData ? "sun.horizon.fill" : "iphone").font(.title2).foregroundStyle(Glow.accent)
            Text(hasData ? "Nothing waiting" : "Open Momentum on your iPhone").font(Glow.heading(15))
            Text(hasData ? "Open your iPhone to see today's plan." : "Your goals show up here once it has.")
                .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .listRowBackground(Color.clear)
    }
}

extension View {
    func watchCard() -> some View {
        listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }
}

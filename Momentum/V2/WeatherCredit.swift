//
//  WeatherCredit.swift
//  Momentum
//
//  Apple asks for its Weather mark and a link to the data sources wherever the weather is shown.
//

import SwiftUI

struct WeatherCredit: View {
    private static let sources = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    var body: some View {
        Link(destination: Self.sources) {
            HStack(spacing: 5) {
                Text("\(Image(systemName: "apple.logo")) Weather").fontWeight(.semibold)
                Text("Data sources").underline()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Apple Weather, data sources")
    }
}

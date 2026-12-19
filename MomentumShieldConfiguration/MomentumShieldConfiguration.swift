//
//  MomentumShieldConfiguration.swift
//  MomentumShieldConfiguration
//
//  What a locked app shows instead of iOS's plain "restricted" screen: that Momentum
//  locked it, why, and how it opens. The button is handled by MomentumShieldAction.
//

import ManagedSettings
import ManagedSettingsUI
import UIKit

final class MomentumShieldConfiguration: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(ShieldReason.find(app: application.token), name: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(ShieldReason.find(app: application.token, category: category.token), name: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(ShieldReason.find(web: webDomain.token), name: webDomain.domain)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(ShieldReason.find(category: category.token, web: webDomain.token), name: webDomain.domain)
    }

    private func make(_ reason: ShieldReason, name: String?) -> ShieldConfiguration {
        let app = name ?? "This app"
        switch reason {
        case .paired(let theme, let themeName):
            let colors = Self.colors[theme] ?? Self.colors["focus"]!
            return ShieldConfiguration(
                backgroundBlurStyle: .systemThinMaterialLight,
                backgroundColor: colors.background,
                icon: Self.symbol("key.fill", colors.ink),
                title: .init(text: "\(app) opens during \(themeName)", color: colors.ink),
                subtitle: .init(text: "You paired it with your \(themeName.lowercased()) goals in Momentum. Start a session to open it, or earn a few minutes by finishing a goal on time.",
                                color: colors.ink.withAlphaComponent(0.75)),
                primaryButtonLabel: .init(text: "Start a \(themeName.lowercased()) session", color: .white),
                primaryButtonBackgroundColor: colors.ink,
                secondaryButtonLabel: .init(text: "Not now", color: colors.ink))
        case .windDown(let wake):
            let ink = UIColor(hex: 0x1A2A52)
            return ShieldConfiguration(
                backgroundBlurStyle: .systemThinMaterialDark,
                backgroundColor: UIColor(hex: 0x1A2A52).withAlphaComponent(0.6),
                icon: Self.symbol("moon.zzz.fill", .white),
                title: .init(text: "\(app) is resting", color: .white),
                subtitle: .init(text: "Wind down keeps it closed until \(Self.clock(wake)). Momentum turns this on and off in Me → Wind down.",
                                color: UIColor.white.withAlphaComponent(0.8)),
                primaryButtonLabel: .init(text: "OK", color: ink),
                primaryButtonBackgroundColor: .white)
        case .other:
            let ink = UIColor(hex: 0x231A52)
            return ShieldConfiguration(
                backgroundBlurStyle: .systemThinMaterialLight,
                backgroundColor: UIColor(hex: 0xE3D9FF).withAlphaComponent(0.7),
                icon: Self.symbol("lock.fill", ink),
                title: .init(text: "Locked by Momentum", color: ink),
                subtitle: .init(text: "You chose to keep \(app) closed for now. You can change that in Momentum.", color: ink.withAlphaComponent(0.75)),
                primaryButtonLabel: .init(text: "Open Momentum", color: .white),
                primaryButtonBackgroundColor: ink,
                secondaryButtonLabel: .init(text: "Not now", color: ink))
        }
    }

    private static func symbol(_ name: String, _ color: UIColor) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .bold))?
            .withTintColor(color, renderingMode: .alwaysOriginal)
    }

    private static func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", (minute / 60) % 24, minute % 60)
    }

    /// Mirrors GlowTheme: a light wash of the theme's first colour, and its ink.
    private static let colors: [String: (background: UIColor, ink: UIColor)] = [
        "focus": (UIColor(hex: 0xFFC79A), UIColor(hex: 0x4A1F23)),
        "learn": (UIColor(hex: 0xCCB6FF), UIColor(hex: 0x231A52)),
        "move": (UIColor(hex: 0xA8EFC9), UIColor(hex: 0x16402F)),
        "create": (UIColor(hex: 0xFFDC8A), UIColor(hex: 0x4A2A0E)),
        "meditate": (UIColor(hex: 0xB6D6FF), UIColor(hex: 0x1A2A52)),
        "chores": (UIColor(hex: 0xCFE8AE), UIColor(hex: 0x22401F)),
        "side": (UIColor(hex: 0xFFB6D2), UIColor(hex: 0x42143A)),
    ]
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

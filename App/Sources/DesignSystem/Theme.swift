import SwiftUI
import UIKit

enum AppTheme {
    static let background = Color.black
    static let card = Color(hex: 0x1C1C1E)
    static let secondarySurface = Color(hex: 0x2C2C2E)
    static let accent = Color(hex: 0xFF5E00)
    static let accentLight = Color(hex: 0xFF7724)
    static let cardBorder = Color.white.opacity(0.10)
    static let subtleText = Color(hex: 0x8E8E93)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    init(hexString: String?, fallback: Color = AppTheme.accent) {
        guard let hexString else {
            self = fallback
            return
        }
        var cleaned = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            self = fallback
            return
        }
        self.init(hex: value)
    }
}

struct FitnessCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 24
    var backgroundColor: Color = AppTheme.card
    var borderColor: Color = AppTheme.cardBorder

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
    }
}

extension View {
    func fitnessCard(
        cornerRadius: CGFloat = 24,
        backgroundColor: Color = AppTheme.card,
        borderColor: Color = AppTheme.cardBorder
    ) -> some View {
        modifier(
            FitnessCardModifier(
                cornerRadius: cornerRadius,
                backgroundColor: backgroundColor,
                borderColor: borderColor
            )
        )
    }
}

@MainActor
enum Haptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

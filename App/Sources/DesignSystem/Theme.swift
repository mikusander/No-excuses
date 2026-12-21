import SwiftUI
import UIKit

enum AppTheme {
    static let background = Color.black
    static let card = Color(hex: 0x1C1C1E)
    static let secondarySurface = Color(hex: 0x2C2C2E)
    static let accent = Color(hex: 0xFF5E00)
    static let accentLight = Color(hex: 0xFF7724)
    static let cardBorder = Color.white.opacity(0.08)
    static let subtleText = Color(hex: 0xA1A1A6)

    enum Spacing {
        static let tight: CGFloat = 4
        static let compact: CGFloat = 8
        static let regular: CGFloat = 12
        static let page: CGFloat = 16
        static let section: CGFloat = 20
        static let roomy: CGFloat = 24
    }

    enum Radius {
        static let field: CGFloat = 12
        static let panel: CGFloat = 18
        static let card: CGFloat = 24
    }

    static let folderColorPalette: [(name: String, hex: String)] = [
        ("Arancione", "#FF5E00"),
        ("Blu", "#3B82F6"),
        ("Verde", "#10B981"),
        ("Viola", "#A855F7"),
        ("Rosa", "#F43F5E"),
        ("Ambra", "#F59E0B"),
    ]

    static func metric(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .monospaced)
    }
    static let touchSize: CGFloat = 44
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
        switch cleaned.lowercased() {
        case "orange":
            self = Color(hex: 0xFF5E00)
            return
        case "cyan":
            self = Color(hex: 0x06B6D4)
            return
        case "blue":
            self = Color(hex: 0x3B82F6)
            return
        case "emerald", "green":
            self = Color(hex: 0x10B981)
            return
        case "purple":
            self = Color(hex: 0xA855F7)
            return
        case "rose", "red":
            self = Color(hex: 0xF43F5E)
            return
        case "amber":
            self = Color(hex: 0xF59E0B)
            return
        case "yellow":
            self = Color(hex: 0xEAB308)
            return
        default:
            break
        }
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

// MARK: - Card Style

struct FitnessCardModifier: ViewModifier {
    var cornerRadius: CGFloat = AppTheme.Radius.card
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
                    .strokeBorder(borderColor, lineWidth: 0.75)
            )
    }
}

// MARK: - Apple Liquid Glass (iOS 26+ con fallback iOS 18)

struct LiquidGlassContainer<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

private struct LiquidGlassShapeModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(resolvedGlass(), in: shape)
                .contentShape(shape)
        } else {
            content
                .background(tint?.opacity(0.18) ?? Color.clear, in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(
                        tint?.opacity(0.45) ?? Color.white.opacity(0.14),
                        lineWidth: 0.75
                    )
                )
                .contentShape(shape)
        }
    }

    @available(iOS 26.0, *)
    private func resolvedGlass() -> Glass {
        let base: Glass = tint.map { Glass.regular.tint($0) } ?? Glass.regular
        return interactive ? base.interactive() : base
    }
}

private struct ApplePrimaryButtonModifier: ViewModifier {
    var tint: Color = AppTheme.accent

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .foregroundStyle(tint == AppTheme.accent ? Color.black : Color.primary)
                .buttonStyle(.glassProminent)
                .tint(tint)
                .controlSize(.large)
        } else {
            content
                .foregroundStyle(tint == AppTheme.accent ? Color.black : Color.primary)
                .buttonStyle(.borderedProminent)
                .tint(tint)
                .controlSize(.large)
        }
    }
}

private struct AppleSecondaryButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .buttonStyle(.glass)
                .controlSize(.large)
        } else {
            content
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
    }
}

extension View {
    func fitnessCard(
        cornerRadius: CGFloat = AppTheme.Radius.card,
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

    func liquidGlassPill(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlassShapeModifier(shape: Capsule(), tint: tint, interactive: interactive))
    }

    func liquidGlassCircle(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlassShapeModifier(shape: Circle(), tint: tint, interactive: interactive))
    }

    func liquidGlassSurface(
        cornerRadius: CGFloat = 22,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassShapeModifier(
                shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                tint: tint,
                interactive: interactive
            )
        )
    }

    func applePrimaryButtonStyle(tint: Color = AppTheme.accent) -> some View {
        modifier(ApplePrimaryButtonModifier(tint: tint))
    }

    func appleSecondaryButtonStyle() -> some View {
        modifier(AppleSecondaryButtonModifier())
    }
}

// MARK: - Haptics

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

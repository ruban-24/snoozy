import LetItBrewAppCore
import SwiftUI

extension SnoozyColors {
    static let moonDotEdge = dynamic(light: 0xAF8613, dark: 0xAF8613, lightAlpha: 0x4D / 255, darkAlpha: 0x4D / 255)
    static let quietGrey = dynamic(light: 0x8993A8, dark: 0x8993A8)
    static let notchMuted = dynamic(light: 0xC3CBDF, dark: 0xC3CBDF)
    static let notchInk = dynamic(light: 0x1B2350, dark: 0x1B2350)
    static let notchRule = Color.white.opacity(0x1F / 255)
}

private struct MenuSurfaceKey: EnvironmentKey {
    static let defaultValue = MenuSurface.menu
}

private struct DismissMenuSurfaceKey: EnvironmentKey {
    static let defaultValue: (@MainActor () -> Void)? = nil
}

extension EnvironmentValues {
    var menuSurface: MenuSurface {
        get { self[MenuSurfaceKey.self] }
        set { self[MenuSurfaceKey.self] = newValue }
    }

    var dismissMenuSurface: (@MainActor () -> Void)? {
        get { self[DismissMenuSurfaceKey.self] }
        set { self[DismissMenuSurfaceKey.self] = newValue }
    }
}

struct StatusDot: View {
    let color: Color
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct MoonDot: View {
    var glows = false

    var body: some View {
        StatusDot(color: SnoozyColors.moon)
            .overlay(Circle().strokeBorder(SnoozyColors.moonDotEdge, lineWidth: 0.5))
            .background {
                if glows {
                    Circle().fill(SnoozyColors.moon.opacity(0x38 / 255)).padding(-3)
                }
            }
    }
}

struct WarningSymbol: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle")
            .font(.system(size: 13, weight: .medium))
            .frame(width: 14, height: 14)
            .accessibilityHidden(true)
    }
}

struct DurationChipStyle: ButtonStyle {
    let surface: MenuSurface
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        Chip(configuration: configuration, style: self)
    }

    private struct Chip: View {
        let configuration: Configuration
        let style: DurationChipStyle
        @State private var isHovered = false

        var body: some View {
            let isNotch = style.surface == .notch
            configuration.label
                .font(.system(size: 12, weight: style.weight))
                .lineLimit(1)
                .foregroundStyle(style.foreground)
                .padding(.horizontal, isNotch ? 12 : 8)
                .frame(minWidth: isNotch ? 38 : nil, maxWidth: isNotch ? nil : .infinity)
                .frame(height: isNotch ? 26 : 22)
                .background(style.background(hovered: isHovered), in: Capsule())
                .opacity(configuration.isPressed ? 0.7 : 1)
                .modifier(SnoozyFocusRing(shape: Capsule(), color: isNotch ? SnoozyColors.moon : SnoozyColors.menuAccent))
                .contentShape(Capsule())
                .onHover { isHovered = $0 }
        }
    }

    private var weight: Font.Weight {
        guard surface == .notch else { return .medium }
        return isSelected ? .bold : .regular
    }

    private var foreground: Color {
        switch (surface, isSelected) {
        case (.notch, true): SnoozyColors.notchInk
        case (.notch, false): .white
        case (.menu, true): .white
        case (.menu, false): .primary
        }
    }

    private func background(hovered: Bool) -> Color {
        switch (surface, isSelected) {
        case (.notch, true): SnoozyColors.moon.opacity(hovered ? 0.85 : 1)
        case (.notch, false): hovered ? Color.white.opacity(0.18) : SnoozyColors.notchButton
        case (.menu, true): SnoozyColors.menuAccent.opacity(hovered ? 0.85 : 1)
        case (.menu, false): hovered ? SnoozyColors.menuPillHover : SnoozyColors.menuPill
        }
    }
}

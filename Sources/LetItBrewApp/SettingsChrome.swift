import AppKit
import SwiftUI

enum SettingsStyle {
    static let width: CGFloat = 660
    static let toolbarHeight: CGFloat = 84
    static let maximumPaneHeight: CGFloat = 669

    static let toolbarTop = SnoozyColors.dynamic(light: 0xE9EFF9, dark: 0x202A3B)
    static let toolbarBottom = SnoozyColors.dynamic(light: 0xF5F7FA, dark: 0x1C212C)
    static let selectedTab = SnoozyColors.dynamic(light: 0x1B2350, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.1)
    static let warning = SnoozyColors.dynamic(light: 0x794606, dark: 0xFFDC8B)
    static let waitingRim = fixed(0xAF8613, alpha: 0x4D / 255)
    static let inactive = fixed(0x8993A8)

    static func fixed(_ hex: UInt32, alpha: CGFloat = 1) -> Color {
        SnoozyColors.dynamic(light: hex, dark: hex, lightAlpha: alpha, darkAlpha: alpha)
    }
}

struct SettingsTabBar: View {
    @Binding var selection: SettingsPane

    var body: some View {
        VStack(spacing: 6) {
            Text(selection.title)
                .settingsType(13, .semibold, lineSpacing: 2)
                .foregroundStyle(SnoozyColors.ink)
                .accessibilityHidden(true)
            HStack(spacing: 2) {
                ForEach(SettingsPane.allCases) { pane in
                    tab(pane)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Settings sections")
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity)
        .frame(height: SettingsStyle.toolbarHeight, alignment: .top)
        .background(LinearGradient(
            colors: [SettingsStyle.toolbarTop, SettingsStyle.toolbarBottom],
            startPoint: .top,
            endPoint: .bottom
        ))
        .overlay(alignment: .bottom) {
            SnoozyColors.edge.frame(height: 0.5)
        }
    }

    private func tab(_ pane: SettingsPane) -> some View {
        let isSelected = pane == selection
        return Button {
            selection = pane
        } label: {
            VStack(spacing: 3) {
                Image(systemName: pane.systemImage)
                    .symbolRenderingMode(.monochrome)
                    .font(.system(size: 15, weight: .medium))
                    .frame(height: 18)
                    .foregroundStyle(isSelected ? SnoozyColors.menuAccent : SnoozyColors.tertiaryText)
                Text(pane.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? SnoozyColors.ink : SnoozyColors.tertiaryText)
            }
        }
        .buttonStyle(SettingsTabStyle(isSelected: isSelected))
        .focusEffectDisabled()
        .accessibilityLabel(pane.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("settings-tab-\(pane.id)")
    }
}

private struct SettingsTabStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        configuration.label
            .frame(width: 70, height: 44)
            .background(shape.fill(isSelected ? SettingsStyle.selectedTab : .clear))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .modifier(SnoozyFocusRing(shape: shape, color: SnoozyColors.menuAccent))
            .contentShape(shape)
    }
}

struct SettingsWindowChrome: NSViewRepresentable {
    let title: String

    func makeNSView(context: Context) -> ChromeView {
        ChromeView()
    }

    func updateNSView(_ view: ChromeView, context: Context) {
        view.title = title
    }

    final class ChromeView: NSView {
        var title = "" {
            didSet { apply() }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        private func apply() {
            guard let window else { return }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.titlebarSeparatorStyle = .none
            window.styleMask.insert(.fullSizeContentView)
            if window.title != title { window.title = title }
        }
    }
}

struct SettingsGroup<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .settingsType(13, .semibold)
                    .foregroundStyle(SnoozyColors.ink)
                    .padding(.leading, 2)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .settingsCard()
        }
    }
}

extension View {
    func settingsType(_ size: CGFloat, _ weight: Font.Weight = .regular, lineSpacing: CGFloat = 1) -> some View {
        font(.system(size: size, weight: weight))
            .lineSpacing(lineSpacing)
            .padding(.vertical, lineSpacing / 2)
    }

    func settingsCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return background(shape.fill(SnoozyColors.card))
            .overlay(shape.strokeBorder(SnoozyColors.edge, lineWidth: 0.5).allowsHitTesting(false))
    }

    func settingsRowPadding() -> some View {
        frame(minHeight: 26)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
    }

    func settingsSwitch() -> some View {
        toggleStyle(SnoozySwitchStyle(accent: SnoozyColors.menuAccent))
            .labelsHidden()
    }
}

struct SettingsRowDivider: View {
    var body: some View {
        SnoozyColors.divider
            .frame(height: 0.5)
            .padding(.horizontal, 12)
            .frame(height: 0, alignment: .top)
    }
}

struct SettingsRow<Accessory: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            SettingsRowLabel(title: title, subtitle: subtitle)
            Spacer(minLength: 0)
            accessory
        }
        .settingsRowPadding()
    }
}

struct SettingsRowLabel: View {
    let title: String
    var subtitle: String?
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .settingsType(13)
                .foregroundStyle(isEnabled ? SnoozyColors.ink : SnoozyColors.secondaryText)
            if let subtitle {
                Text(subtitle)
                    .settingsType(11.5)
                    .foregroundStyle(SnoozyColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 463, alignment: .leading)
            }
        }
    }
}

struct SettingsToggleRow: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .settingsSwitch()
                .accessibilityHint(subtitle ?? "")
        }
    }
}

struct SettingsNote: View {
    let text: String
    var lineSpacing: CGFloat = 1

    var body: some View {
        Text(text)
            .settingsType(11.5, lineSpacing: lineSpacing)
            .foregroundStyle(SnoozyColors.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsWarning: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            SettingsWarningSymbol()
            Text(text)
                .settingsType(12)
                .foregroundStyle(SnoozyColors.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct SettingsWarningSymbol: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(SettingsStyle.warning)
            .accessibilityHidden(true)
    }
}

struct SettingsStatusDot: View {
    let color: Color
    var rim = Color.clear

    var body: some View {
        Circle()
            .fill(color)
            .overlay(Circle().strokeBorder(rim, lineWidth: 0.5))
            .frame(width: 7, height: 7)
            .accessibilityHidden(true)
    }
}

struct HiddenWindowToolbarBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            content
        }
    }
}

struct SettingsPaneScroll<Content: View>: View {
    var topInset: CGFloat = 16
    var bottomInset: CGFloat = 20
    var spacing: CGFloat = 14
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, topInset)
            .padding(.bottom, bottomInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: SettingsStyle.maximumPaneHeight)
        .fixedSize(horizontal: false, vertical: true)
    }
}

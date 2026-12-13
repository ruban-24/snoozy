import AppKit
import LetItBrewAppCore
import SwiftUI

extension SnoozyColors {
    /// The menu follows macOS: system blue, not the app's navy accent that Settings uses.
    static let menuAccent = Color(nsColor: .systemBlue)
    static let menuPill = dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.1)
    static let menuPillHover = dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.11, darkAlpha: 0.17)
    static let menuRowHover = dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.12)
    static let needsYouPill = dynamic(light: 0xFF9F0A, dark: 0xFF9F0A, lightAlpha: 0.18, darkAlpha: 0.2)
    static let needsYouPillText = dynamic(light: 0xA35200, dark: 0xFFB340)
    static let notchRowHover = Color.white.opacity(0.08)
    static let notchEyebrow = Color.white.opacity(0.72)
}

struct RowHoverHighlight: ViewModifier {
    let surface: MenuSurface
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(
                isHovered ? (surface == .notch ? SnoozyColors.notchRowHover : SnoozyColors.menuRowHover) : .clear,
                in: RoundedRectangle(cornerRadius: surface == .notch ? 8 : 6, style: .continuous)
            )
            .onHover { isHovered = $0 }
    }
}

extension View {
    func rowHoverHighlight(_ surface: MenuSurface) -> some View {
        modifier(RowHoverHighlight(surface: surface))
    }
}

struct MenuSeparator: View {
    var body: some View {
        Divider()
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .accessibilityHidden(true)
    }
}

/// A full-width, 26 pt menu item: label on the left, anything on the right, a hover highlight.
struct MenuItemRow<Trailing: View>: View {
    let title: String
    var height: CGFloat = 26
    let action: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                trailing
            }
            .padding(.horizontal, 9)
            .frame(height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowHoverHighlight(.menu)
    }
}

struct MenuChevron: View {
    var systemName = "chevron.right"

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
    }
}

/// The small agent mark used inside pills. Logos that read on a dark or light background stand
/// alone; the rest keep a small well so a black or white logo never disappears into the menu.
struct PillLogo: View {
    let toolID: String
    var side: CGFloat = 15

    var body: some View {
        if Self.standsAlone(toolID) {
            AgentLogo(toolID: toolID)
                .frame(width: side, height: side)
        } else {
            AgentLogo(toolID: toolID)
                .frame(width: side - 4, height: side - 4)
                .frame(width: side, height: side)
                .background(Circle().fill(AgentLogo.wellFill(toolID: toolID, light: SnoozyColors.logoWell)))
        }
    }

    private static func standsAlone(_ toolID: String) -> Bool {
        ["claude", "codex", "antigravity"].contains(toolID.lowercased())
    }
}

/// Holds the AppKit view a SwiftUI control sits on, so a native menu can open from it.
@MainActor
final class MenuAnchor {
    weak var view: NSView?
}

struct MenuAnchorReader: NSViewRepresentable {
    let anchor: MenuAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        anchor.view = view
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    @objc private func run() {
        handler()
    }
}

enum KeepAwakeMenu {
    enum Placement {
        case beside
        case below
    }

    /// Opens the keep-awake presets as a native menu, beside a menu row or below a notch button.
    @MainActor
    static func open(
        from anchor: MenuAnchor,
        placement: Placement,
        model: LetItBrewAppModel,
        showUntil: @escaping () -> Void
    ) {
        guard let view = anchor.view else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        if model.isPaused {
            let caption = NSMenuItem(title: MenuKeepAwakePresentationPolicy.pausedCaption, action: nil, keyEquivalent: "")
            caption.isEnabled = false
            menu.addItem(caption)
            menu.addItem(.separator())
        }
        for preset in ManualSessionLength.presets {
            let title = if case .duration(let interval) = preset.length {
                MenuDurationText(interval).spoken
            } else {
                preset.label
            }
            menu.addItem(ClosureMenuItem(title) { model.startManualSession(preset.length) })
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Until…", handler: showUntil))
        menu.addItem(ClosureMenuItem("Indefinitely") { model.startManualSession(.indefinitely) })

        let top = view.isFlipped ? view.bounds.minY : view.bounds.maxY
        let bottom = view.isFlipped ? view.bounds.maxY : view.bounds.minY
        let point: NSPoint = switch placement {
        case .below:
            NSPoint(x: view.bounds.minX, y: bottom + (view.isFlipped ? 4 : -4))
        case .beside:
            NSPoint(x: fitsOnTheRight(menu, of: view) ? view.bounds.maxX + 4 : view.bounds.minX - menu.size.width - 4, y: top)
        }
        menu.popUp(positioning: nil, at: point, in: view)
    }

    @MainActor
    private static func fitsOnTheRight(_ menu: NSMenu, of view: NSView) -> Bool {
        guard let window = view.window, let screen = window.screen ?? NSScreen.main else { return true }
        let frame = window.convertToScreen(view.convert(view.bounds, to: nil))
        return screen.visibleFrame.maxX - frame.maxX >= menu.size.width + 8
    }
}

/// Moon-yellow text that shows a faint pill under the pointer, for the notch's text actions.
struct NotchTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration)
    }

    private struct Label: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(SnoozyColors.moon)
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Color.white.opacity(isHovered ? 0.12 : 0), in: Capsule())
                .opacity(configuration.isPressed ? 0.7 : 1)
                .contentShape(Capsule())
                .onHover { isHovered = $0 }
        }
    }
}

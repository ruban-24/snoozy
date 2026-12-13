import LetItBrewAppCore
import LetItBrewCore
import SwiftUI

struct AgentShelf: View {
    let items: [AgentShelfItem]
    var variant = TileVariant.welcome
    let action: (AgentShelfItem) -> Void

    static let slowCheckDelay: Duration = .milliseconds(500)
    private static let firstShelfCount = 5
    private static let copilotShare: CGFloat = 1.22

    private var metrics: AgentShelfMetrics { .init(variant: variant) }

    var body: some View {
        switch variant {
        case .welcome:
            VStack(spacing: AgentShelfMetrics.shelfSpacing) {
                shelf(Array(items.prefix(Self.firstShelfCount)), width: AgentShelfMetrics.width)
                shelf(Array(items.dropFirst(Self.firstShelfCount)), width: AgentShelfMetrics.width * 0.82)
            }
            .frame(maxWidth: .infinity)
        case .settings:
            let connected = items.filter { $0.state == .connected }.count
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Connections")
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("\(connected) of \(items.count) connected")
                        .monospacedDigit()
                        .foregroundStyle(connected > 0 ? SnoozyColors.connectedText : SnoozyColors.secondaryText)
                }
                .settingsType(13, .semibold)
                .foregroundStyle(SnoozyColors.ink)
                .padding(.horizontal, 2)
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            SnoozyColors.edge
                                .frame(height: 0.5)
                                .padding(.leading, 43)
                                .padding(.trailing, 5)
                        }
                        AgentShelfButton(item: item, variant: variant, metrics: metrics) { action(item) }
                    }
                }
                .padding(.horizontal, 7)
                .settingsCard()
            }
        }
    }

    private func shelf(_ items: [AgentShelfItem], width: CGFloat) -> some View {
        let shares = items.map { $0.agent == .copilot ? Self.copilotShare : 1 }
        let unit = (width - AgentShelfMetrics.sideInset * 2) / max(shares.reduce(0, +), 1)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(zip(items, shares)), id: \.0.id) { item, share in
                AgentShelfButton(item: item, variant: variant, metrics: metrics) { action(item) }
                    .frame(width: unit * share)
            }
        }
        .padding(.top, AgentShelfMetrics.topInset)
        .padding(.bottom, AgentShelfMetrics.bottomInset)
        .frame(width: width)
        .background {
            shape
                .fill(metrics.panel)
                .shadow(color: SnoozyColors.shelfShadow, radius: 7, y: 6)
        }
        .overlay {
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.22), location: 0),
                            .init(color: .clear, location: 0.12),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        }
        .overlay(shape.strokeBorder(SnoozyColors.shelfEdge, lineWidth: 0.7).allowsHitTesting(false))
    }
}

private struct AgentShelfMetrics {
    let variant: TileVariant

    static let width: CGFloat = 554
    static let shelfSpacing: CGFloat = 20
    static let sideInset: CGFloat = 9
    static let topInset: CGFloat = 18
    static let bottomInset: CGFloat = 15

    static let nameGap: CGFloat = 9
    static let nameHeight: CGFloat = 16

    private var isWelcome: Bool { variant == .welcome }
    var panel: Color { isWelcome ? SnoozyColors.shelf : SnoozyColors.card }
    var wellSide: CGFloat { isWelcome ? 64 : 28 }
    var wellRadius: CGFloat { isWelcome ? 17 : 7 }
    var logoSide: CGFloat { isWelcome ? 48 : 20 }
    var nameSize: CGFloat { isWelcome ? 12 : 13 }
    var statusSize: CGFloat { 11.5 }
    var focusRing: Color { isWelcome ? SnoozyColors.accent : SnoozyColors.menuAccent }
}

private struct AgentShelfButton: View {
    let item: AgentShelfItem
    let variant: TileVariant
    let metrics: AgentShelfMetrics
    let action: () -> Void

    @State private var settledItem: AgentShelfItem?
    @State private var checkIsSlow = false
    @State private var isHovered = false
    @State private var showsTrustHint = false
    @State private var nameWidth: CGFloat = 0
    @Environment(\.isEnabled) private var isEnabled

    private var isChecking: Bool { item.state == .checking }

    private var shown: AgentShelfItem {
        guard isChecking, !checkIsSlow, let settledItem else { return item }
        return settledItem
    }

    var body: some View {
        agentButton
            .frame(maxWidth: .infinity)
            .overlay(alignment: variant == .welcome ? .top : .leading) {
                if item.agent == .codex, item.state != .notFound {
                    switch variant {
                    case .welcome:
                        CodexTrustHint(isShown: $showsTrustHint, panel: metrics.panel)
                            .offset(x: -29, y: -9)
                    case .settings:
                        CodexTrustHint(isShown: $showsTrustHint, panel: metrics.panel)
                            .padding(.leading, 42 + nameWidth)
                    }
                }
            }
            .zIndex(showsTrustHint ? 1 : 0)
            .onAppear {
                if !isChecking { settledItem = item }
            }
            .onChange(of: item) { _, item in
                if item.state != .checking { settledItem = item }
            }
            .task(id: isChecking) {
                checkIsSlow = false
                guard isChecking else { return }
                try? await Task.sleep(for: AgentShelf.slowCheckDelay)
                if !Task.isCancelled { checkIsSlow = true }
            }
    }

    @ViewBuilder private var agentButton: some View {
        let button = Button(action: action) {
            switch variant {
            case .welcome: tile
            case .settings: row
            }
        }
        .buttonStyle(AgentShelfButtonStyle(ring: metrics.focusRing))
        .disabled(!item.isEnabled)
        .onHover { isHovered = $0 }

        switch variant {
        case .welcome:
            button
                .accessibilityLabel(shown.agent.displayName)
                .accessibilityValue(shown.spokenStatus)
                .accessibilityAddTraits(shown.mark == .tick || shown.mark == .lock ? .isSelected : [])
        case .settings:
            button
                .help(shown.help)
                .accessibilityLabel("Watch \(shown.agent.displayName)")
                .accessibilityAddTraits(.isToggle)
                .accessibilityValue(shown.spokenStatus)
                .accessibilityHint(item.isOutlined
                    ? "Stop watching \(shown.agent.displayName) sessions"
                    : "Watch \(shown.agent.displayName) sessions")
        }
    }

    private var tile: some View {
        VStack(spacing: 0) {
            well
            Text(shown.agent.displayName)
                .font(.system(size: metrics.nameSize, weight: .semibold))
                .foregroundStyle(shown.state == .notFound ? SnoozyColors.secondaryText : SnoozyColors.ink)
                .lineLimit(1)
                .frame(height: AgentShelfMetrics.nameHeight)
                .padding(.top, AgentShelfMetrics.nameGap)
            status
                .frame(height: 15)
                .padding(.top, 1)
        }
        .contentShape(Rectangle())
    }

    private var row: some View {
        HStack(spacing: 10) {
            well
            Text(shown.agent.displayName)
                .font(.system(size: metrics.nameSize))
                .foregroundStyle(shown.state == .notFound ? SnoozyColors.secondaryText : SnoozyColors.ink)
                .lineLimit(1)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nameWidth = $0 }
            Spacer(minLength: 8)
            switch shown.state {
            case .connected, .checking, .needsAttention:
                status
            case .available, .selected, .notFound, .disconnected:
                EmptyView()
            }
            SnoozySwitchVisual(isOn: shown.isOutlined, accent: SnoozyColors.menuAccent)
        }
        .padding(.horizontal, 5)
        .frame(height: 44)
        .background {
            if isHovered, isEnabled, item.isEnabled {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(SettingsStyle.selectedTab.opacity(0.6))
            }
        }
        .contentShape(Rectangle())
    }

    private var well: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.wellRadius, style: .continuous)
        let isPi = shown.agent == .pi
        let isWelcome = variant == .welcome
        return AgentLogo(toolID: shown.agent.rawValue)
            .frame(width: metrics.logoSide, height: metrics.logoSide)
            .frame(width: metrics.wellSide, height: metrics.wellSide)
            .background {
                shape
                    .fill(AgentLogo.wellFill(toolID: shown.agent.rawValue, light: .white))
                    .shadow(color: SnoozyColors.shelfWellShadow, radius: isWelcome ? 2.5 : 1, y: isWelcome ? 2 : 1)
            }
            .overlay(shape.strokeBorder(isPi ? SnoozyColors.piWellEdge : SnoozyColors.shelfWellEdge, lineWidth: 0.5))
            .overlay {
                if isWelcome, shown.isOutlined || (isHovered && isEnabled && item.isEnabled) {
                    shape.inset(by: -4).strokeBorder(SnoozyColors.button, lineWidth: 2)
                }
            }
            .overlay(alignment: .top) {
                if isWelcome {
                    mark.offset(x: 29, y: -5)
                }
            }
    }

    @ViewBuilder private var mark: some View {
        switch shown.mark {
        case .ring:
            Circle()
                .fill(metrics.panel)
                .overlay(Circle().strokeBorder(SnoozyColors.shelfRing, lineWidth: 1.25))
                .frame(width: 20, height: 20)
        case .tick:
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(SnoozyColors.buttonInk)
                .frame(width: 20, height: 20)
                .background(Circle().fill(SnoozyColors.button))
                .background(Circle().inset(by: -2).fill(metrics.panel))
        case .lock:
            Image(systemName: "lock")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SnoozyColors.secondaryText)
                .frame(width: 22, height: 22)
                .background(Circle().fill(SnoozyColors.neutralButton))
                .background(Circle().inset(by: -1.5).fill(metrics.panel))
                .frame(width: 20, height: 20)
        case nil:
            EmptyView()
        }
    }

    private var status: some View {
        HStack(spacing: 5) {
            switch shown.state {
            case .connected:
                Circle()
                    .fill(SnoozyColors.connected)
                    .frame(width: 6, height: 6)
            case .checking:
                ProgressView()
                    .controlSize(.mini)
            case .needsAttention:
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(SnoozyColors.needsYouText)
            case .available, .selected, .notFound, .disconnected:
                EmptyView()
            }
            Text(shown.status)
                .fontWeight(shown.state == .connected && variant == .welcome ? .semibold : .regular)
                .foregroundStyle(statusInk)
                .lineLimit(1)
                .contentTransition(.opacity)
        }
        .font(.system(size: metrics.statusSize))
        .animation(.easeInOut(duration: 0.15), value: shown)
    }

    private var statusInk: Color {
        switch shown.state {
        case .connected: SnoozyColors.connectedText
        case .needsAttention: SnoozyColors.needsYouText
        case .available, .selected, .notFound, .disconnected, .checking: SnoozyColors.secondaryText
        }
    }
}

private struct AgentShelfButtonStyle: ButtonStyle {
    let ring: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .modifier(SnoozyFocusRing(shape: RoundedRectangle(cornerRadius: 10, style: .continuous), color: ring))
    }
}

private struct CodexTrustHint: View {
    @Binding var isShown: Bool
    let panel: Color
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Button {
            isShown = true
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(SnoozyColors.secondaryText)
                .frame(width: 16, height: 16)
                .background(Circle().inset(by: -2).fill(panel))
                .modifier(SnoozyFocusRing(shape: Circle()))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .focused($isFocused)
        .onHover {
            isHovered = $0
            isShown = isHovered || isFocused
        }
        .onChange(of: isFocused) { isShown = isHovered || isFocused }
        .accessibilityLabel("Trust once in Codex")
        .accessibilityHint("Choose Trust the next time Codex asks about Snoozy.")
        .overlay(alignment: .topLeading) {
            if isShown {
                Text("Trust once in Codex. Choose Trust the next time Codex asks about Snoozy.")
                    .font(.system(size: 12))
                    .foregroundStyle(SnoozyColors.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(width: 196, alignment: .leading)
                    .background {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(SnoozyColors.card)
                            .shadow(color: SnoozyColors.hintShadow, radius: 8, y: 4)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(SnoozyColors.edge, lineWidth: 0.5))
                    .offset(y: 31)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

import AppKit
import LetItBrewAppCore
import LetItBrewCore
import SwiftUI

extension View {
    @MainActor
    func refreshesOnActivationAndPowerChanges(_ model: LetItBrewAppModel) -> some View {
        onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification
        )) { _ in
            model.applicationDidBecomeActive()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: Notification.Name.NSProcessInfoPowerStateDidChange
        )) { _ in
            model.refreshNow()
        }
    }
}

struct MenuBarContentView: View {
    static let surfaceSpace = "menu-surface"
    private static let menuWidth: CGFloat = 340
    var surface: MenuSurface = .menu
    @EnvironmentObject private var model: LetItBrewAppModel
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismissMenuSurface) private var dismissSurface
    @Environment(\.sessionCardHost) private var cardHost
    @Environment(\.controlActiveState) private var controlActiveState
    @StateObject private var card = SessionCardController()
    @State private var openPlan: MenuBoardPlan?
    @State private var showsUntil = false
    @State private var keepAwakeAnchor = MenuAnchor()
    @FocusState private var focus: MenuFocus?
    @AccessibilityFocusState private var accessibilityFocus: MenuFocus?

    var body: some View {
        Group {
            if case .report = model.uninstallState {
                uninstallRecovery
            } else {
                ordinaryContent
            }
        }
        .environment(\.menuSurface, surface)
    }

    private var isNotch: Bool { surface == .notch }

    private var ordinaryContent: some View {
        VStack(spacing: isNotch ? 10 : 0) {
            ForEach(MenuSectionOrderPolicy.sections, id: \.self) { section in
                sectionView(section)
            }
        }
        .padding(isNotch ? 0 : 5)
        .frame(width: isNotch ? nil : Self.menuWidth)
        .coordinateSpace(.named(Self.surfaceSpace))
        .overlayPreferenceValue(SessionButtonAnchorKey.self, alignment: .topLeading) { sessionCard($0) }
        .background(SurfaceVisibilityReader { $0 ? surfaceOpened() : surfaceClosed() })
        .onAppear {
            card.handlesEscape = !isNotch
            cardHost?(card)
            surfaceOpened()
        }
        .onDisappear {
            surfaceClosed()
            cardHost?(nil)
            model.cancelUpdate(from: .menuBar)
        }
        .onChange(of: model.hasLoadedSessionSnapshot) { surfaceOpened() }
        .onChange(of: boardContents) { boardContentsChanged() }
        .onChange(of: controlActiveState) { _, state in
            if state == .inactive { card.update { $0.dismiss() } }
        }
        .onReceive(card.focusRequests) { target in
            focus = target
            if accessibilityFocus != nil { accessibilityFocus = target }
        }
        .task { model.refreshNow() }
        .confirmationDialog(
            updateConfirmationTitle,
            isPresented: updateConfirmationBinding,
            titleVisibility: .visible
        ) {
            Button("Install Update") { model.confirmUpdate() }
            Button("Cancel", role: .cancel) { model.cancelUpdate(from: .menuBar) }
        } message: {
            Text(updateConfirmationMessage)
        }
    }

    @ViewBuilder
    private func sectionView(_ section: MenuSection) -> some View {
        switch section {
        case .header:
            if isNotch {
                notchHeader
            } else {
                menuHeader
            }
        case .keepAwake:
            if !isNotch {
                MenuSeparator()
                KeepAwakeRowView(entry: keepAwakeEntry, showsUntil: $showsUntil)
            } else if model.keepAwakeRow != nil || showsUntil {
                KeepAwakeRowView(entry: keepAwakeEntry, showsUntil: $showsUntil)
            }
        case .notices:
            notices
        case .board:
            if let plan = boardPlan, !plan.rows.isEmpty {
                if !isNotch { MenuSeparator() }
                sessionBoard(plan)
            }
        case .alertsTip:
            if model.showsAlertsTip {
                if !isNotch { MenuSeparator() }
                alertsTip
            }
        case .footer:
            if isNotch {
                notchFooter
            } else {
                MenuSeparator()
                footer
            }
        }
    }

    private var keepAwakeEntry: MenuKeepAwakeEntry {
        MenuKeepAwakePresentationPolicy.entry(
            surface: surface,
            keepsAwake: model.presentationState == .awake,
            showsSessions: boardPlan.map { !$0.rows.isEmpty } ?? false
        )
    }

    private var uninstallRecovery: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                WarningSymbol()
                Text("Uninstall needs attention")
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(isNotch ? Color.white : Color.primary)
            Text("Cleanup still needs your attention. Open the instructions to finish and quit Snoozy.")
                .font(.system(size: 12))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(mutedColor)
            Button("Show Cleanup Instructions") { showSettings() }
                .buttonStyle(SnoozyButtonStyle(kind: .primary, surface: surface))
        }
        .padding(isNotch ? 0 : 14)
        .frame(width: isNotch ? nil : Self.menuWidth, alignment: .leading)
    }

    private var header: MenuHeaderPresentation {
        let state: MenuHeaderState = switch model.presentationState {
        case .awake: .awake
        case .idle: .idle
        case .paused: .paused
        }
        return MenuHeaderPresentationPolicy.resolve(
            MenuHeaderInput(
                state: state,
                awakeSince: model.awakeSince,
                lastStretch: model.lastStretch,
                rows: model.sessions,
                holdCount: model.holdRows.count,
                releaseConstraint: model.releaseConstraint,
                manualSessionDetail: model.manualSessionHeaderDetail,
                batteryPercentOnBattery: model.currentPower.onBattery ? model.currentPower.batteryPercent : nil
            ),
            formatTime: { $0.formatted(date: .omitted, time: .shortened) }
        )
    }

    private var menuHeader: some View {
        let header = header
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    if header.isLive {
                        MoonDot(glows: true)
                    } else {
                        StatusDot(color: SnoozyColors.quietGrey.opacity(0.6))
                    }
                    switch header.headline {
                    case .awakeFor(let since):
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("Awake for")
                            AwakeDurationText(since: since)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                    case .text(let title):
                        Text(title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                if let detail = header.detail {
                    menuDetailLine(header, text: detail)
                }
                if let attention = batteryAttention {
                    batteryAttentionLine(attention)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            enabledSwitch
                .accessibilitySortPriority(-1)
        }
        .padding(EdgeInsets(top: 8, leading: 9, bottom: 9, trailing: 9))
        .accessibilityElement(children: .contain)
    }

    private func menuDetailLine(_ header: MenuHeaderPresentation, text: String) -> some View {
        HStack(spacing: 6) {
            if header.needsYou {
                StatusDot(color: SnoozyColors.orange, size: 7)
            } else if !header.agentToolIDs.isEmpty {
                HStack(spacing: -2) {
                    ForEach(header.agentToolIDs.prefix(3), id: \.self) { PillLogo(toolID: $0, side: 13) }
                }
                .accessibilityHidden(true)
            }
            Text(withBattery(text, header.batteryPercent, unit: "% battery"))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .help(batteryPresentation?.text ?? "")
    }

    private var notchHeader: some View {
        let header = header
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(header.eyebrow)
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(SnoozyColors.notchEyebrow)
                    .accessibilityAddTraits(.isHeader)
                switch header.headline {
                case .awakeFor(let since):
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            notchTime(since)
                            notchDetailText(header).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            notchTime(since)
                            notchDetailText(header)
                        }
                    }
                case .text(let title):
                    Text(title)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    notchDetailText(header)
                }
                if let attention = batteryAttention {
                    batteryAttentionLine(attention)
                        .padding(.top, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if model.keepAwakeRow == nil, case .menu(let title) = keepAwakeEntry {
                notchKeepAwakeButton(title)
            }
            enabledSwitch
        }
    }

    private func notchTime(_ since: Date) -> some View {
        AwakeDurationText(since: since)
            .font(.system(size: 28, weight: .bold))
            .tracking(-0.8)
            .foregroundStyle(SnoozyColors.moon)
            .lineLimit(1)
            .fixedSize()
    }

    @ViewBuilder
    private func notchDetailText(_ header: MenuHeaderPresentation) -> some View {
        if let detail = header.notchDetail {
            HStack(spacing: 6) {
                if header.needsYou {
                    StatusDot(color: SnoozyColors.orange, size: 7)
                }
                Text(withBattery(detail, header.batteryPercent, unit: "%"))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.8))
            .help(batteryPresentation?.text ?? "")
        }
    }

    private func withBattery(_ text: String, _ percent: Int?, unit: String) -> String {
        percent.map { "\(text) · \($0)\(unit)" } ?? text
    }

    private func notchKeepAwakeButton(_ title: String) -> some View {
        Button {
            KeepAwakeMenu.open(from: keepAwakeAnchor, placement: .below, model: model) { showsUntil = true }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(.white)
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .frame(height: 26)
            .background(Color.white.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(SnoozyFocusRing(shape: Capsule(), color: SnoozyColors.moon))
        .background(MenuAnchorReader(anchor: keepAwakeAnchor))
        .accessibilityHint("Shows how long to keep your Mac awake")
    }

    private var mutedColor: Color {
        isNotch ? SnoozyColors.notchMuted : Color.secondary
    }

    @ViewBuilder
    private var enabledSwitch: some View {
        let isOn = Binding(get: { model.isEnabled }, set: { model.setEnabled($0) })
        if isNotch {
            Toggle("Snoozy enabled", isOn: isOn)
                .toggleStyle(SnoozySwitchStyle(surface: surface))
                .accessibilityHint("Controls whether working agents may keep this Mac awake")
        } else {
            Toggle("Snoozy enabled", isOn: isOn)
                .toggleStyle(.switch)
                .tint(SnoozyColors.menuAccent)
                .controlSize(.small)
                .labelsHidden()
                .accessibilityHint("Controls whether working agents may keep this Mac awake")
        }
    }

    private var batteryAttention: MenuBatteryPresentation? {
        batteryPresentation.flatMap { $0.isAttention ? $0 : nil }
    }

    private func batteryAttentionLine(_ presentation: MenuBatteryPresentation) -> some View {
        HStack(spacing: 6) {
            WarningSymbol()
            Text(presentation.text)
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(isNotch ? Color.white : Color.primary)
    }

    @ViewBuilder
    private var notices: some View {
        let rows = otherSupplementaryRows
        let attention = visibleSetupAttention
        if !rows.isEmpty || attention != nil {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    supplementaryRow(row)
                }
                if let attention {
                    setupAttentionRow(attention)
                }
            }
        }
    }

    @ViewBuilder
    private func supplementaryRow(_ row: MenuSupplementaryRow) -> some View {
        switch row {
        case .holdReleaseFailure(let message):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                WarningSymbol()
                Text(message)
                    .font(.system(size: 12))
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Retry") { model.setEnabled(false) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(actionColor)
                    .help("Try to release every sleep hold again")
            }
            .foregroundStyle(isNotch ? Color.white : Color.primary)
            .padding(.horizontal, rowInset)
            .padding(.vertical, 5)

        case .battery(let presentation):
            batteryAttentionLine(presentation)
                .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                .padding(.horizontal, rowInset)

        case .update(let version):
            noticeRow(
                icon: { Image(systemName: "arrow.down.circle").font(.system(size: 12)).frame(width: 15) },
                title: "Update \(version.description) available",
                actionTitle: "Install"
            ) {
                model.presentAvailableUpdate(on: .menuBar)
            }
        }
    }

    private func setupAttentionRow(_ attention: MenuSetupAttentionPresentation) -> some View {
        noticeRow(
            icon: { attentionMark(attention.tone).frame(width: isNotch ? 15 : 7) },
            title: attention.title,
            actionTitle: attention.actionTitle
        ) {
            openSetup(attention)
        }
        .help(attention.detail)
        .accessibilityLabel("\(attention.title), \(attention.detail)")
        .accessibilityHint(attention.actionTitle)
    }

    private func noticeRow<Icon: View>(
        @ViewBuilder icon: () -> Icon,
        title: String,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                icon()
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(isNotch ? Color.white : Color.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(actionTitle)
                    .font(.system(size: 12.5, weight: isNotch ? .semibold : .regular))
                    .foregroundStyle(isNotch ? SnoozyColors.moon : Color.secondary)
                MenuChevron()
            }
            .padding(.horizontal, rowInset)
            .frame(height: isNotch ? 28 : 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowHoverHighlight(surface)
    }

    private var rowInset: CGFloat { isNotch ? 8 : 9 }

    private var actionColor: Color { isNotch ? SnoozyColors.moon : SnoozyColors.menuAccent }

    @ViewBuilder
    private func attentionMark(_ tone: MenuSetupAttentionPresentation.Tone) -> some View {
        switch tone {
        case .setup: MoonDot()
        case .attention: WarningSymbol()
        }
    }

    private func openSetup(_ attention: MenuSetupAttentionPresentation) {
        if attention.opensClosedLid {
            model.requestedSettingsPane = .closedLid
        }
        showSettings()
    }

    private var alertsTip: some View {
        HStack(spacing: isNotch ? 6 : 5) {
            Image(systemName: "bell")
                .font(.system(size: 12))
                .foregroundStyle(mutedColor)
                .frame(width: 15)
                .accessibilityHidden(true)
            Text(AlertsTipPolicy.title)
                .font(.system(size: isNotch ? 12.5 : 12))
                .foregroundStyle(isNotch ? Color.white : Color.primary)
                .lineLimit(1)
                .help(AlertsTipPolicy.detail)
            Spacer(minLength: 0)
            turnOnAlertsButton
            Button { model.dismissAlertsTip() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .frame(width: isNotch ? 16 : 14, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(mutedColor)
            .help("Not now")
            .accessibilityLabel("Not now")
        }
        .padding(.horizontal, rowInset)
        .frame(height: 28)
    }

    @ViewBuilder
    private var turnOnAlertsButton: some View {
        let button = Button("Turn On") { model.setDesktopAlerts(true) }
            .accessibilityHint(AlertsTipPolicy.detail)
        if isNotch {
            button
                .buttonStyle(NotchTextButtonStyle())
        } else {
            button
                .buttonStyle(DurationChipStyle(surface: .menu))
                .fixedSize()
        }
    }

    private func sessionBoard(_ plan: MenuBoardPlan) -> some View {
        let contents = boardContents
        let repeatedNames = plan.repeatedFolderNames
        return ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(plan.rows) { row in
                        Group {
                            if plan.isVacant(row, in: contents) {
                                Color.clear.accessibilityHidden(true)
                            } else {
                                boardRow(
                                    row.content,
                                    contents: contents,
                                    repeatedNames: repeatedNames
                                )
                            }
                        }
                        .frame(height: row.height)
                        .overlay(alignment: .top) {
                            if row.divider == .quiet {
                                Divider().padding(.horizontal, 9).offset(y: -row.gap / 2)
                            }
                        }
                        .padding(.top, row.gap)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: plan.height)
            .onChange(of: focus) { old, new in
                focusChanged(to: new, scroll: scroll)
                if new == nil, let target = focusTarget(afterRemoving: old?.sessionID) { focus = target }
            }
            .onChange(of: accessibilityFocus) { old, new in
                focusChanged(to: new, scroll: scroll)
                if new == nil, let target = focusTarget(afterRemoving: old?.sessionID) { accessibilityFocus = target }
            }
        }
    }

    @ViewBuilder
    private func boardRow(
        _ content: MenuBoardPlan.Content,
        contents: MenuBoardContents,
        repeatedNames: Set<String>
    ) -> some View {
        switch content {
        case .section(let section):
            Text(isNotch ? section.title.uppercased() : section.title)
                .font(.system(size: isNotch ? 10.5 : 11, weight: isNotch ? .bold : .semibold))
                .tracking(isNotch ? 1 : 0)
                .foregroundStyle(sectionColor(section))
                .padding(.leading, rowInset)
                .padding(.bottom, 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .accessibilityLabel(section.title)
                .accessibilityAddTraits(.isHeader)

        case .waiting(let item):
            if let session = contents.session(item.id) {
                WaitingSessionRow(
                    item: MenuRepositorySessionPresentation(session: session, shortID: item.shortID),
                    focus: sessionFocus,
                    actions: sessionActions
                )
            }

        case .folder(let folder):
            SessionFolderRow(
                folder: folder,
                repeatsName: repeatedNames.contains(folder.project),
                contents: contents,
                focus: sessionFocus,
                actions: sessionActions,
                card: card
            )

        case .hold(let id):
            if let hold = contents.hold(id) {
                HoldRowView(hold: hold)
            }
        }
    }

    private func sectionColor(_ section: MenuBoardSection) -> Color {
        if section == .needsYou { return SnoozyColors.needsYouPillText }
        return isNotch ? SnoozyColors.notchEyebrow : Color.secondary
    }

    @ViewBuilder
    private func sessionCard(_ anchors: [String: Anchor<CGRect>]) -> some View {
        GeometryReader { proxy in
            if let id = card.selectedID, let anchor = anchors[id],
               let session = boardContents.session(id),
               let slot = boardPlan?.slot(id) {
                let placement = cardPlacement(button: proxy[anchor], in: proxy.size, session: session, slot: slot)
                SessionCardView(
                    session: session,
                    shortID: slot.shortID,
                    placement: placement,
                    isStopFocused: focus == .stopTracking(id),
                    actions: sessionActions,
                    onHover: { isOnCard in card.update { $0.pointerOnCard(isOnCard) } }
                )
                .offset(x: placement.frame.minX, y: placement.frame.minY)
                .onChange(of: placement, initial: true) { card.update { $0.cardFrame = placement.frame } }
            }
        }
    }

    private func cardPlacement(
        button: CGRect,
        in size: CGSize,
        session: MenuSessionPresentation,
        slot: SessionButtonSlot
    ) -> SessionCardPlacement {
        SessionCardPlacement(
            button: button,
            surface: surface,
            contentSize: size,
            height: SessionCardView.height(for: session, on: surface),
            prefersAbove: boardPlan?.hasLine(below: slot.id) ?? false
        )
    }

    private var boardContents: MenuBoardContents {
        MenuBoardContents(sessions: model.sessions, holds: model.holdRows)
    }

    private var boardPlan: MenuBoardPlan? {
        openPlan ?? (model.hasLoadedSessionSnapshot ? makeBoardPlan() : nil)
    }

    private func makeBoardPlan() -> MenuBoardPlan {
        MenuBoardPlan(
            items: MenuBoardLayoutPolicy.items(
                waiting: model.sessions.filter(\.isWaiting),
                groups: model.sessionGroups,
                holds: model.holdRows,
                order: model.sessionOrder
            ),
            surface: surface,
            measure: SessionTextMeasure.width,
            measureName: SessionTextMeasure.folderNameWidth
        )
    }

    private func surfaceOpened() {
        guard openPlan == nil, model.hasLoadedSessionSnapshot else { return }
        let plan = makeBoardPlan()
        openPlan = plan
#if DEBUG
        if let id = DesignPreviewSession.selectedID(in: plan) { card.update { $0.showDetails(id) } }
#endif
    }

    private func surfaceClosed() {
        openPlan = nil
        showsUntil = false
        card.update { $0.dismiss() }
    }

    private var sessionFocus: SessionFocus {
        SessionFocus(keyboard: $focus, accessibility: $accessibilityFocus)
    }

    private var sessionActions: SessionActions {
        SessionActions(
            open: { open($0) },
            showDetails: { session in card.update { $0.showDetails(session.id) } },
            stopTracking: { stopTracking($0) }
        )
    }

    private func focusChanged(to new: MenuFocus?, scroll: ScrollViewProxy) {
        let slot = new?.sessionID.flatMap { boardPlan?.slot($0) }
        if let id = new?.sessionID { scroll.scrollTo(MenuFocus.open(id)) }
        card.update { $0.focusChanged(to: new, showsCard: slot != nil) }
    }

    private func focusTarget(afterRemoving id: String?) -> MenuFocus? {
        id.flatMap { boardPlan?.focusTarget(afterRemoving: $0, in: boardContents) }
    }

    private func boardContentsChanged() {
        let contents = boardContents
        card.update { $0.sessionsChanged { contents.session($0) != nil } }
        let keyboardTarget = focusTarget(afterRemoving: focus?.sessionID)
        let accessibilityTarget = focusTarget(afterRemoving: accessibilityFocus?.sessionID)
        if openPlan?.hasRemovedItems(in: contents) == true { openPlan = makeBoardPlan() }
        if let keyboardTarget { focus = keyboardTarget }
        if let accessibilityTarget { accessibilityFocus = accessibilityTarget }
    }

    private func open(_ session: MenuSessionPresentation) {
        guard let pid = SessionActivationPolicy.agentPID(for: session, in: model.sessions + model.idleSessions)
        else { return }
        card.update { $0.dismiss() }
        model.bringSessionForward(agentPID: pid)
        dismissSurface?()
    }

    private func stopTracking(_ session: MenuSessionPresentation) {
        card.update { $0.dismiss() }
        model.stopTrackingSession(id: session.id, toolID: session.toolID)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            menuCommand("Settings…", shortcut: "⌘,") { showSettings() }
                .keyboardShortcut(",")
                .menuFocus(sessionFocus, .settings)
            menuCommand("Quit Snoozy", shortcut: "⌘Q") { model.cleanQuit() }
                .keyboardShortcut("q")
        }
    }

    private func menuCommand(_ title: String, shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                Spacer(minLength: 12)
                Text(shortcut)
                    .font(.system(size: 13))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowHoverHighlight(.menu)
    }

    private var notchFooter: some View {
        HStack(spacing: 16) {
            if let status = closedLidStatus {
                HStack(spacing: 7) {
                    closedLidMark(status.tone)
                    Text(status.text)
                        .font(.system(size: 12))
                        .foregroundStyle(SnoozyColors.notchMuted)
                        .lineLimit(1)
                    if let actionTitle = closedLidActionTitle(status.tone) {
                        Button(actionTitle) {
                            model.requestedSettingsPane = .closedLid
                            showSettings()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SnoozyColors.moon)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            notchCommand("Settings", systemImage: "gearshape") { showSettings() }
                .keyboardShortcut(",")
                .menuFocus(sessionFocus, .settings)
            notchCommand("Quit", systemImage: "power") { model.cleanQuit() }
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .overlay(alignment: .top) { SnoozyColors.notchRule.frame(height: 1) }
    }

    private func closedLidActionTitle(_ tone: NotchClosedLidStatus.Tone) -> String? {
        switch tone {
        case .setup: "Set up"
        case .attention: "Repair"
        case .ready, .off: nil
        }
    }

    private func notchCommand(
        _ title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12))
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 12.5))
            }
            .foregroundStyle(.white)
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var closedLidStatus: NotchClosedLidStatus? {
        NotchClosedLidStatus.resolve(
            closedLidEnabled: model.keepWorkingWithLidClosed,
            recoveryState: model.daemonRecoveryState,
            reconnectPending: model.daemonReconnectGrace.isPending,
            holdsLidClosed: model.ownsLidClosedHold
        )
    }

    @ViewBuilder
    private func closedLidMark(_ tone: NotchClosedLidStatus.Tone) -> some View {
        switch tone {
        case .ready: StatusDot(color: SnoozyColors.connected)
        case .setup: MoonDot()
        case .attention: WarningSymbol().foregroundStyle(.white)
        case .off: StatusDot(color: SnoozyColors.quietGrey)
        }
    }

    private var batteryPresentation: MenuBatteryPresentation? {
        MenuBatteryPresentationPolicy.resolve(
            power: model.currentPower,
            batteryFloor: Int(model.batteryFloor),
            releaseConstraint: model.releaseConstraint
        )
    }

    private var otherSupplementaryRows: [MenuSupplementaryRow] {
        MenuSupplementaryRowPolicy.rows(
            holdReleaseFailure: model.holdReleaseFailure,
            availableVersion: model.availableUpdate?.version
        )
    }

    /// The notch footer already shows the closed-lid status and its Set up link,
    /// so the notch drops a closed-lid notice that would only repeat it.
    private var visibleSetupAttention: MenuSetupAttentionPresentation? {
        guard let attention = setupAttention else { return nil }
        if isNotch, attention.opensClosedLid, closedLidStatus.flatMap({ closedLidActionTitle($0.tone) }) != nil { return nil }
        return attention
    }

    private var setupAttention: MenuSetupAttentionPresentation? {
        MenuSetupAttentionPolicy.presentation(for: MenuSetupAttentionInput(
            hasUpdateResult: model.updateCompletionReport != nil,
            closedLidNeedsAttention: model.daemonNeedsSetupAttention,
            closedLidNeedsRepair: ClosedLidSetupAttentionPolicy.needsRepair(
                recoveryState: model.daemonRecoveryState
            ),
            closedLidAwaitsApproval: MenuSetupAttentionPolicy.awaitsApproval(model.daemonRecoveryState),
            connectedAgentCount: model.agentHooks.filter {
                $0.state == .connected && $0.disposition == .managed
            }.count
        ))
    }

    private var updateConfirmationTitle: String {
        guard case .available(let release) = model.updateState else {
            return "Install Snoozy update?"
        }
        return "Install Snoozy \(release.version)?"
    }

    private var updateConfirmationMessage: String {
        "Snoozy will download and verify the signed update, briefly quit, safely transition its closed-lid service if present, and relaunch. Your settings and session records stay in place."
    }

    private var updateConfirmationBinding: Binding<Bool> {
        Binding(
            get: {
                guard model.updateConfirmationSurface == .menuBar,
                      case .available = model.updateState
                else { return false }
                return true
            },
            set: { presented in
                if !presented && !model.updateInProgress {
                    model.cancelUpdate(from: .menuBar)
                }
            }
        )
    }

    private func showSettings() {
        openSettings()
        NSApp.activate(ignoringOtherApps: true)
        dismissSurface?()
    }
}

private struct HoldRowView: View {
    let hold: MenuHoldPresentation
    @Environment(\.menuSurface) private var surface

    private var isNotch: Bool { surface == .notch }

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "terminal")
                .font(.system(size: 11.5))
                .foregroundStyle(isNotch ? SnoozyColors.notchMuted : Color.secondary)
                .frame(width: 15, height: 15)
            Text(hold.title)
                .font(.system(size: 13, weight: isNotch ? .medium : .regular))
                .foregroundStyle(isNotch ? Color.white : Color.primary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 6)
            Text(hold.elapsedText)
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(isNotch ? SnoozyColors.notchMuted : Color.secondary)
                .lineLimit(1)
                .help("Holding for \(hold.elapsedText)")
        }
        .padding(.horizontal, isNotch ? 8 : 9)
        .frame(height: MenuBoardMetrics.rowHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(hold.title), \(hold.subtitle), active for \(hold.elapsedTime.spoken)")
    }
}

private func previewSession(
    id: String,
    tool: String,
    state: SessionState = .working,
    cwd: String,
    updatedAt: Date,
    activeTime: TimeInterval = 300,
    pid: Int32? = nil
) -> SessionRecord {
    SessionRecord(
        id: id,
        tool: tool,
        state: state,
        detail: state == .working ? "running-command" : nil,
        cwd: cwd,
        pid: pid,
        updatedAt: updatedAt,
        lastEvent: state == .working ? "PreToolUse" : "Stop",
        startedAt: updatedAt.addingTimeInterval(-activeTime),
        accumulatedWorkingTime: activeTime
    )
}

#Preview("Zero visible — stored Idle") {
    let now = Date()
    MenuBarContentView()
        .environmentObject(LetItBrewAppModel.preview(sessions: [
            previewSession(
                id: "stored-idle", tool: "claude", state: .idle,
                cwd: "/Projects/idle", updatedAt: now.addingTimeInterval(-30)
            ),
        ], now: now))
}

#Preview("Hold running beside an agent") {
    let now = Date()
    MenuBarContentView()
        .environmentObject(LetItBrewAppModel.preview(
            sessions: [
                previewSession(
                    id: "codex-flat", tool: "codex",
                    cwd: "/Projects/snoozy", updatedAt: now.addingTimeInterval(-5)
                ),
            ],
            holds: [
                HoldRecord(pid: 4_182, label: "npm run build",
                           startedAt: now.addingTimeInterval(-1_520)),
            ],
            now: now
        ))
}

#Preview("One flat Codex session") {
    let now = Date()
    MenuBarContentView()
        .environmentObject(LetItBrewAppModel.preview(sessions: [
            previewSession(
                id: "codex-flat", tool: "codex",
                cwd: "/Projects/snoozy", updatedAt: now.addingTimeInterval(-5)
            ),
        ], now: now))
}

#Preview("Six sessions in one folder — two lines") {
    let now = Date()
    MenuBarContentView()
        .environmentObject(LetItBrewAppModel.preview(sessions: (0..<6).map { index in
            previewSession(
                id: "shared-100\(index)",
                tool: index.isMultiple(of: 2) ? "codex" : "claude",
                cwd: "/Projects/shared",
                updatedAt: now.addingTimeInterval(TimeInterval(-index)),
                activeTime: TimeInterval(300 + index * 60),
                pid: ProcessInfo.processInfo.processIdentifier
            )
        }, now: now))
}

#Preview("Long names, no known process — dark") {
    let now = Date()
    MenuBarContentView()
        .environmentObject(LetItBrewAppModel.preview(sessions: [
            previewSession(
                id: "long-7f3a", tool: "copilot",
                cwd: "/Projects/a-very-long-folder-name-for-one-project", updatedAt: now, activeTime: 37_260
            ),
            previewSession(
                id: "long-c5b0", tool: "an agent with a long name of its own", state: .waiting,
                cwd: "/Projects/a-very-long-folder-name-for-one-project", updatedAt: now.addingTimeInterval(-1)
            ),
        ], now: now))
        .preferredColorScheme(.dark)
}

#Preview("Same folder name — separate full paths") {
    let now = Date()
    MenuBarContentView()
        .environmentObject(LetItBrewAppModel.preview(sessions: [
            previewSession(
                id: "projects-app", tool: "codex",
                cwd: "/Projects/app", updatedAt: now
            ),
            previewSession(
                id: "archive-app", tool: "claude",
                cwd: "/Archive/app", updatedAt: now.addingTimeInterval(-1)
            ),
        ], now: now))
}

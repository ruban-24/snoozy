import LetItBrewAppCore
import SwiftUI

struct ClosedLidSettingsPane: View {
    @EnvironmentObject private var model: LetItBrewAppModel
    @Binding var presentedRecovery: RecoveryGuidance?

    var body: some View {
        let helper = BackgroundHelperPresentationPolicy.resolve(
            closedLidEnabled: model.keepWorkingWithLidClosed,
            recoveryState: model.daemonRecoveryState
        )
        let guidance = helper.requiresAttention
            ? OperationRecoveryCatalog.closedLid(state: model.daemonRecoveryState)
            : nil

        return SettingsPaneScroll {
            SettingsGroup {
                if let guidance {
                    attentionRow(helper, guidance: guidance)
                } else {
                    statusRow(helper)
                }
            }

            switches

            if guidance == nil {
                SettingsGroup(title: "Service") {
                    SettingsRow(
                        title: "Closed-lid service",
                        subtitle: "The service lets your Mac sleep if Snoozy stops responding."
                    ) {
                        if helper.showsProgress {
                            ProgressView()
                                .controlSize(.small)
                                .accessibilityLabel(helper.status)
                        } else {
                            Button("Repair") { model.refreshBackgroundHelper() }
                                .buttonStyle(.bordered)
                                .accessibilityHint("Checks the closed-lid service again and restarts it if needed")
                        }
                    }
                    .disabled(!model.keepWorkingWithLidClosed)
                    displaySleepStatus
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                }
            } else {
                displaySleepStatus
                    .padding(.horizontal, 2)
            }
        }
        .onAppear { model.refreshBackgroundHelper() }
    }

    private var card: ClosedLidCard {
        ClosedLidCard(
            closedLidEnabled: model.keepWorkingWithLidClosed,
            recoveryState: model.daemonRecoveryState
        )
    }

    private func statusRow(_ helper: BackgroundHelperPresentation) -> some View {
        let status = card.status.hasSuffix(".") || card.status.hasSuffix("…") ? card.status : card.status + "."
        return HStack(alignment: .top, spacing: 10) {
            Group {
                if helper.showsProgress {
                    ProgressView()
                        .controlSize(.mini)
                        .accessibilityHidden(true)
                } else {
                    Circle()
                        .fill(model.keepWorkingWithLidClosed && model.daemonRecoveryState == .ready
                            ? SnoozyColors.connected
                            : SettingsStyle.inactive)
                        .frame(width: 9, height: 9)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 14, height: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(card.title)
                    .settingsType(13, .semibold)
                    .foregroundStyle(SnoozyColors.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("\(status) \(card.explanation)")
                    .settingsType(11.5)
                    .foregroundStyle(SnoozyColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func attentionRow(_ helper: BackgroundHelperPresentation, guidance: RecoveryGuidance) -> some View {
        HStack(alignment: .top, spacing: 10) {
            SettingsWarningSymbol()
                .frame(width: 14, height: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(card.title)
                    .settingsType(13, .semibold)
                    .foregroundStyle(SnoozyColors.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(card.status)
                    .settingsType(11.5)
                    .foregroundStyle(SettingsStyle.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .help(helper.detail)
                Text(card.explanation)
                    .settingsType(11.5)
                    .foregroundStyle(SnoozyColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    ForEach(Array(helper.actions.enumerated()), id: \.offset) { _, action in
                        switch action {
                        case .setUp:
                            Button("Repair") { model.setUpDaemon() }
                                .buttonStyle(.borderedProminent)
                        case .retry:
                            Button("Repair") { model.retryDaemonConnection() }
                                .buttonStyle(.borderedProminent)
                        case .openBackgroundItems:
                            Button("Open Background Items…") { model.openLoginItemSettings() }
                                .buttonStyle(.borderedProminent)
                                .help(LoginItemsWording.current.directions)
                        }
                    }
                    Button("What happened?") { presentedRecovery = guidance }
                        .buttonStyle(.bordered)
                }
                .padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var switches: some View {
        SettingsGroup(title: "Closed lid") {
            SettingsToggleRow(
                title: "Keep agents working when the lid is closed",
                subtitle: "The service runs on your Mac. Agent data stays here unless you turn on phone alerts.",
                isOn: Binding(
                    get: { model.keepWorkingWithLidClosed },
                    set: { model.setKeepWorkingWithLidClosed($0) }
                )
            )
            SettingsRowDivider()
            SettingsToggleRow(
                title: "Use Low Power Mode while the lid is closed",
                subtitle: model.keepWorkingWithLidClosed
                    ? "Snoozy turns it on while agents work without an external display. It restores your preference when you open the lid or work ends."
                    : "Available when closed lid is on.",
                isOn: $model.useLowPowerModeWithLidClosed
            )
            .disabled(!model.keepWorkingWithLidClosed)

            if let message = model.lowPowerModeMessage {
                SettingsWarning(text: message)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private var displaySleepStatus: some View {
        if model.lidCloseDisplaySleepInProgress {
            ProgressView("Turning off displays…")
                .controlSize(.small)
                .font(.system(size: 12))
        }
        if let message = model.lidCloseDisplaySleepMessage {
            SettingsWarning(text: message)
        }
    }
}

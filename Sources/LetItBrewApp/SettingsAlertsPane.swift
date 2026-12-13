import LetItBrewAppCore
import SwiftUI

struct AlertsSettingsPane: View {
    @EnvironmentObject private var model: LetItBrewAppModel
    @Binding var showsPhoneSetup: Bool

    var body: some View {
        Group {
            if showsPhoneSetup, model.phoneAlerts.isOn {
                PhoneAlertsSettingsSection(phone: model.phoneAlerts) {
                    showsPhoneSetup = false
                }
            } else {
                overview
            }
        }
        .onAppear {
            model.refreshDesktopAlertAuthorization()
            if !model.phoneAlerts.isOn { showsPhoneSetup = false }
        }
        .onChange(of: model.phoneAlerts.isOn) { _, isOn in
            if !isOn { showsPhoneSetup = false }
        }
    }

    private var overview: some View {
        SettingsPaneScroll {
            SettingsGroup(title: "Tell me when") {
                HStack(spacing: 18) {
                    Toggle("Needs you", isOn: $model.needsYouAlerts)
                        .help("After an agent waits for 30 seconds")
                    Toggle("Finished", isOn: $model.finishedAlerts)
                        .help("Agents and held commands that ran for at least 3 minutes")
                    Toggle("Battery or heat", isOn: $model.stoppedForPowerAlerts)
                        .help("Battery or heat lets your Mac sleep")
                    Toggle("Wi-Fi drops", isOn: $model.wifiDroppedAlerts)
                        .help("Wi-Fi drops while the lid is closed")
                }
                .toggleStyle(.checkbox)
                .font(.system(size: 13))
                .foregroundStyle(SnoozyColors.ink)
                .settingsRowPadding()
            }
            .disabled(!model.hasAlertChannel)

            SettingsGroup(title: "Where") {
                SettingsToggleRow(
                    title: "Desktop alerts",
                    subtitle: "Show alerts on this Mac.",
                    isOn: Binding(
                        get: { model.desktopAlerts },
                        set: { model.setDesktopAlerts($0) }
                    )
                )

                if model.desktopAlerts, model.desktopAlertAuthorization == .denied {
                    HStack(spacing: 14) {
                        SettingsWarning(text: "Notifications for Snoozy are turned off in System Settings.")
                        Spacer(minLength: 0)
                        Button("Open Settings…") { DesktopAlerts.openNotificationSettings() }
                            .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                }

                SettingsRowDivider()

                PhoneAlertsSummaryRow(phone: model.phoneAlerts) {
                    showsPhoneSetup = true
                }
            }

            SettingsGroup(title: "Privacy") {
                SettingsToggleRow(
                    title: "Hide project names",
                    subtitle: "Show only the agent name in alerts.",
                    isOn: $model.hideProjectNamesInAlerts
                )
            }
            .disabled(!model.hasAlertChannel)

            SettingsNote(text: "Alerts never include your prompts or questions.")
                .padding(.horizontal, 2)
        }
    }
}

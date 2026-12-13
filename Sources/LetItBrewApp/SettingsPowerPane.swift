import SwiftUI

struct PowerSettingsPane: View {
    @EnvironmentObject private var model: LetItBrewAppModel

    var body: some View {
        SettingsPaneScroll {
            SettingsGroup(title: "Battery") {
                SettingsToggleRow(
                    title: "Keep awake on power adapter",
                    subtitle: "Only keep your Mac awake when it is plugged in.",
                    isOn: $model.onlyWhileConnectedToPower
                )
                SettingsRowDivider()
                batteryFloor
                SettingsRowDivider()
                SettingsToggleRow(
                    title: "Respect Low Power Mode",
                    subtitle: "Lets your Mac sleep when you enable Low Power Mode. Snoozy can still use it with the lid closed.",
                    isOn: $model.respectLowPowerMode
                )
            }

            SettingsGroup(title: "Display") {
                SettingsToggleRow(
                    title: "Let displays sleep while agents work",
                    subtitle: model.allowDisplaysToSleep
                        ? "Your Mac stays awake while the screen turns off."
                        : "The screen stays on only while an agent keeps your Mac awake.",
                    isOn: $model.allowDisplaysToSleep
                )
            }

            SettingsNote(text: "Snoozy lets your Mac sleep if it gets too hot.")
                .padding(.horizontal, 2)
        }
    }

    private var batteryFloor: some View {
        let percent = Int(model.batteryFloor)
        return HStack(spacing: 12) {
            Text("Stop keeping the Mac awake below")
                .settingsType(13)
                .foregroundStyle(SnoozyColors.ink)
                .fixedSize()
                .accessibilityHidden(true)
            Slider(value: $model.batteryFloor, in: 5...50, step: 5) {
                Text("Stop keeping the Mac awake below")
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Stop keeping the Mac awake below")
            .accessibilityValue("\(percent)%")
            .help("5% to 50% in 5% steps")
            .disabled(model.onlyWhileConnectedToPower)
            Text("\(percent)%")
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(model.onlyWhileConnectedToPower ? SnoozyColors.secondaryText : SnoozyColors.ink)
                .frame(width: 36, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .settingsRowPadding()
    }
}

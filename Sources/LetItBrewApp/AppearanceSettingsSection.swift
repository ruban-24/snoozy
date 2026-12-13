import LetItBrewAppCore
import SwiftUI

struct AppearanceSettingsSection: View {
    @Binding var selection: SnoozyLook
    @Binding var home: SnoozyHome
    let notchAvailable: Bool

    var body: some View {
        SettingsGroup(title: "Appearance") {
            VStack(alignment: .leading, spacing: 9) {
                Text("Avatar")
                    .settingsType(13)
                    .foregroundStyle(SnoozyColors.ink)
                SnoozyLookPicker(selection: $selection)
            }
            .padding(.horizontal, 12)
            .padding(.top, 9)
            .padding(.bottom, 12)

            SettingsRowDivider()

            SnoozyHomePicker(home: $home, notchAvailable: notchAvailable)
        }
    }
}

struct SnoozyLookPicker: View {
    @Binding var selection: SnoozyLook

    var body: some View {
        HStack(spacing: 10) {
            ForEach(SnoozyLook.allCases, id: \.self) { look in
                AvatarTile(look: look, isSelected: look == selection, variant: .settings) {
                    selection = look
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Avatar")
    }
}

struct SnoozyHomePicker: View {
    @Binding var home: SnoozyHome
    let notchAvailable: Bool

    var body: some View {
        SettingsRow(
            title: "Show Snoozy in",
            subtitle: notchAvailable
                ? "Beside the notch on the built-in display, or in the menu bar."
                : "Only on a Mac with a notch, while its built-in screen is on."
        ) {
            Picker("Show Snoozy in", selection: $home) {
                ForEach([SnoozyHome.notch, .menuBar], id: \.self) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .disabled(!notchAvailable && home == .menuBar)
        }
    }
}

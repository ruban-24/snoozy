import LetItBrewAppCore
import SwiftUI

struct KeepAwakeRowView: View {
    let entry: MenuKeepAwakeEntry
    @Binding var showsUntil: Bool
    @EnvironmentObject private var model: LetItBrewAppModel
    @Environment(\.menuSurface) private var surface
    @State private var untilTime = ManualSessionUntil.defaultTime(now: Date())
    @State private var anchor = MenuAnchor()

    private var isNotch: Bool { surface == .notch }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let row = model.keepAwakeRow {
                runningLine(row)
            } else {
                switch (surface, entry) {
                case (.menu, .presets):
                    picker
                case (.menu, .menu(let title)):
                    MenuItemRow(title: title, action: openMenu) { MenuChevron() }
                        .background(MenuAnchorReader(anchor: anchor))
                        .accessibilityHint("Shows how long to keep your Mac awake")
                case (.notch, _):
                    EmptyView()
                }
                if showsUntil {
                    untilLine
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: model.keepAwakeRow == nil) { showsUntil = false }
        .onChange(of: showsUntil) { _, shows in
            if shows { untilTime = ManualSessionUntil.defaultTime(now: Date()) }
        }
    }

    private func openMenu() {
        KeepAwakeMenu.open(from: anchor, placement: .beside, model: model) { showsUntil = true }
    }

    private func runningLine(_ row: MenuKeepAwakeRunningPresentation) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 7) {
                runningTitle(row)
                    .font(.system(size: 13, weight: isNotch ? .semibold : .regular))
                    .foregroundStyle(isNotch ? Color.white : Color.primary)
                    .layoutPriority(1)
                Text(row.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(mutedColor)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 2)
            if row.canExtend {
                Button("+1h") { model.extendManualSession() }
                    .buttonStyle(DurationChipStyle(surface: surface))
                    .fixedSize()
                    .accessibilityLabel("Add one hour")
            }
            Button("End") { model.endManualSession() }
                .buttonStyle(DurationChipStyle(surface: surface, isSelected: true))
                .fixedSize()
                .accessibilityLabel("End keep awake session")
        }
        .padding(.horizontal, isNotch ? 8 : 9)
        .frame(height: 28)
    }

    private func runningTitle(_ row: MenuKeepAwakeRunningPresentation) -> Text {
        guard let timeLeft = row.timeLeft else { return Text(row.title) }
        return Text("\(row.status) · ")
            + Text(timeLeft).monospacedDigit()
            + Text(" left")
    }

    private var picker: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Keep awake for")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(EdgeInsets(top: 3, leading: 9, bottom: 2, trailing: 9))
                .accessibilityAddTraits(.isHeader)
            FillingRow(spacing: 5) { chips }
                .padding(EdgeInsets(top: 4, leading: 9, bottom: 6, trailing: 9))
            if model.isPaused {
                Text(MenuKeepAwakePresentationPolicy.pausedCaption)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(EdgeInsets(top: 0, leading: 9, bottom: 4, trailing: 9))
            }
        }
    }

    @ViewBuilder
    private var chips: some View {
        ForEach(ManualSessionLength.presets, id: \.label) { preset in
            Button(preset.label) { model.startManualSession(preset.length) }
                .buttonStyle(DurationChipStyle(surface: surface))
                .accessibilityLabel(spoken(preset))
        }
        Button("Until…") { showsUntil.toggle() }
            .buttonStyle(DurationChipStyle(surface: surface, isSelected: showsUntil))
        Button("Indefinitely") { model.startManualSession(.indefinitely) }
            .buttonStyle(DurationChipStyle(surface: surface))
            .help("Keep awake until you end it")
    }

    private func spoken(_ preset: (label: String, length: ManualSessionLength)) -> String {
        guard case .duration(let interval) = preset.length else { return preset.label }
        return MenuDurationText(interval).spoken
    }

    private var untilLine: some View {
        HStack(spacing: 8) {
            Text("Until")
                .foregroundStyle(isNotch ? Color.white : Color.primary)
            DatePicker("Keep awake until", selection: $untilTime, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.field)
                .fixedSize()
            TimelineView(.everyMinute) { context in
                Text(ManualSessionUntil.dayWord(forPicked: untilTime, now: context.date))
            }
            .font(.system(size: 12))
            .foregroundStyle(mutedColor)
            Spacer(minLength: 8)
            Button("Cancel") { showsUntil = false }
                .buttonStyle(DurationChipStyle(surface: surface))
                .fixedSize()
            Button("Start") {
                model.startManualSession(.until(
                    ManualSessionUntil.deadline(for: untilTime, now: Date())
                ))
            }
            .buttonStyle(DurationChipStyle(surface: surface, isSelected: true))
            .fixedSize()
        }
        .font(.system(size: 13))
        .padding(.horizontal, isNotch ? 8 : 9)
        .frame(height: 30)
    }

    private var mutedColor: Color {
        isNotch ? SnoozyColors.notchMuted : Color.secondary
    }
}

private struct FillingRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let natural = sizes.reduce(gaps(subviews)) { $0 + $1.width }
        return CGSize(width: max(natural, proposal.width ?? natural), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let spare = bounds.width - sizes.reduce(gaps(subviews)) { $0 + $1.width }
        let extra = max(0, spare) / CGFloat(max(1, subviews.count))
        var x = bounds.minX
        for (subview, size) in zip(subviews, sizes) {
            let width = size.width + extra
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: size.height)
            )
            x += width + spacing
        }
    }

    private func gaps(_ subviews: Subviews) -> CGFloat {
        spacing * CGFloat(max(0, subviews.count - 1))
    }
}

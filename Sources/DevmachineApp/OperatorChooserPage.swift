import SwiftUI
import DevmachineCore

/// Starting the Operator: one card per coding harness on this Mac and a
/// plain terminal, the last pick selected. The pick starts the session and
/// becomes its program.
struct OperatorChooserPage: View {
    let harnesses: [HarnessID]
    var last: SessionLaunchChoice?
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settingsStore: SettingsStore
    @Environment(\.harnessSettingsFacade) private var facade
    @Environment(\.dmMetrics) private var m

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: m.pt(12)) {
                DMDialogGlyph(systemImage: "sparkles", size: 52)
                    .padding(.bottom, m.pt(4))
                Text(verbatim: "Open the Operator session with")
                    .font(.dm(20, weight: .bold))
                    .foregroundStyle(Color.dmInk)
                Text(verbatim: last == nil ? Self.subtitle : Self.laterSubtitle)
                    .font(.dm(13))
                    .foregroundStyle(Color.dmMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: m.pt(8)) {
                    ForEach(options) { option in
                        row(option)
                    }
                }
                .padding(.top, m.pt(8))
                HStack(spacing: m.space.xs) {
                    Text(verbatim: "You can change this later in")
                        .font(.dm(12))
                        .foregroundStyle(Color.dmMuted)
                    DMButton("Settings → Coding agents", variant: .link, size: .small) {
                        model.openSettings(.harnesses)
                    }
                }
            }
            .frame(width: m.pt(480))
            .padding(.vertical, m.pt(56))
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.dmContentBg)
    }

    private func row(_ option: HarnessLaunchOption) -> some View {
        let selected = option.choice == last
        let shape = RoundedRectangle(cornerRadius: m.pt(11), style: .continuous)
        return Button { model.chooseOperatorProgram(option.choice) } label: {
            HStack(spacing: m.pt(12)) {
                picture(option)
                    .frame(width: m.pt(34), height: m.pt(34))
                    .clipShape(RoundedRectangle(cornerRadius: m.pt(9), style: .continuous))
                VStack(alignment: .leading, spacing: m.pt(2)) {
                    Text(verbatim: Self.title(for: option))
                        .font(.dm(13.5, weight: .semibold))
                        .foregroundStyle(Color.dmInk)
                    Text(verbatim: Self.detail(for: option.choice, firstPick: last == nil))
                        .font(.dm(12))
                        .foregroundStyle(Color.dmMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if selected {
                    Text(verbatim: "Last pick")
                        .font(.dm(11, weight: .semibold))
                        .foregroundStyle(Color.dmAccent)
                        .padding(.horizontal, m.pt(8))
                        .frame(height: m.pt(22))
                        .background(Color.dmAccent.opacity(0.12), in: Capsule())
                }
            }
            .padding(.horizontal, m.pt(12))
            .padding(.vertical, m.pt(10))
            .background(selected ? Color.dmAccent.opacity(0.06) : Color.dmBand, in: shape)
            .overlay(shape.strokeBorder(selected ? Color.dmAccent.opacity(0.45) : Color.dmDivider, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .demoClickTarget("operator:\(Self.title(for: option))")
    }

    static let subtitle = "Your workshop for devmachine itself: a session in your configuration folder. "
        + "Pick a coding agent you have on this Mac and it starts by explaining what you can do here."
    static let laterSubtitle = "Your workshop for devmachine itself: a session in your configuration folder. "
        + "Your last pick is selected."

    private var options: [HarnessLaunchOption] {
        Self.options(for: harnesses, facade: facade)
    }

    /// The harnesses in the order asked, then the plain terminal last.
    static func options(for harnesses: [HarnessID], facade: HarnessSettingsFacade) -> [HarnessLaunchOption] {
        harnesses.compactMap { id in
            facade.descriptor(for: id).map { HarnessLaunchOption(choice: .harness(id), descriptor: $0) }
        } + [.terminal]
    }

    static func title(for option: HarnessLaunchOption) -> String {
        option.choice == .terminal ? "Terminal only" : option.title
    }

    static func detail(for choice: SessionLaunchChoice, firstPick: Bool) -> String {
        guard case let .harness(id) = choice else { return "A plain shell in the configuration folder." }
        guard firstPick else { return "Starts in the configuration folder." }
        return HarnessPrompt.positional.contains(id)
            ? "Starts by asking: \u{201C}\(HarnessPrompt.operatorIntro)\u{201D}"
            : "Starts in the configuration folder; ask it what you can do here."
    }

    @ViewBuilder
    private func picture(_ option: HarnessLaunchOption) -> some View {
        let tint = option.color ?? Color.dmRowText
        ZStack {
            tint.opacity(0.14)
            if case let .harness(id) = option.choice,
               let icon = HarnessIconLibrary.bundled.icon(
                   for: id, style: settingsStore.settings?.harnessIconStyle ?? .color) {
                Image(nsImage: icon.image)
                    .renderingMode(icon.isTemplate ? .template : .original)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(Color.dmRowText)
                    .frame(width: m.pt(20), height: m.pt(20))
            } else {
                Image(systemName: option.systemImage == "circle.fill" ? "sparkles" : option.systemImage)
                    .font(.dm(15))
                    .foregroundStyle(tint)
            }
        }
    }
}

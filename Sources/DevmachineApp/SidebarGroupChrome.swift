import SwiftUI
import DevmachineCore

struct WorkspaceAvatar: View {
    let name: String
    var size: CGFloat = 18
    @Environment(\.dmMetrics) private var m

    static let tints: [ThemeColorToken] = [.success, .link, .danger, .special, .warning, .info, .caution, .code]

    var tint: Color {
        let sum = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Color.dmCalm(Self.tints[sum % Self.tints.count], saturation: 0.28, brightness: 0.82)
    }

    var body: some View {
        Text(verbatim: name.first.map { String($0).uppercased() } ?? "•")
            .font(.dm(size * 0.55, weight: .bold))
            .foregroundStyle(Color.dmOnAccent)
            .frame(width: m.pt(size), height: m.pt(size))
            .background(tint, in: RoundedRectangle(cornerRadius: m.pt(size * 0.28), style: .continuous))
            .accessibilityHidden(true)
    }
}

struct WorkspaceStateBadges: View {
    let asking: Int
    let running: Int
    @Environment(\.dmMetrics) private var m

    var body: some View {
        HStack(spacing: m.pt(3)) {
            if asking > 0 { badge(asking, .dmCaution) }
            if running > 0 { badge(running, .dmInfo) }
        }
    }

    private func badge(_ count: Int, _ tint: Color) -> some View {
        Text(verbatim: "\(count)")
            .font(.dm(10, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, m.pt(5))
            .frame(height: m.pt(16))
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: m.pt(5), style: .continuous))
    }
}

struct HoverRevealSection<Label: View, Trailing: View>: View {
    let padding: EdgeInsets
    let alwaysShows: Bool
    @ViewBuilder let label: () -> Label
    @ViewBuilder let trailing: () -> Trailing
    @State private var hovering = false

    var body: some View {
        DMSection(padding: padding, label: label, trailing: {
            trailing()
                .opacity(hovering || alwaysShows ? 1 : 0)
                .animation(.easeOut(duration: 0.15), value: hovering)
        })
        .onHover { hovering = $0 }
    }
}

struct SessionTreeGuide: ViewModifier {
    @Environment(\.dmMetrics) private var m

    func body(content: Content) -> some View {
        content
            .padding(.leading, m.pt(15))
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Color.dmDivider)
                    .frame(width: 1)
                    .padding(.leading, m.pt(19))
                    .allowsHitTesting(false)
            }
    }
}

struct SidebarGoToField: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dmMetrics) private var m
    @State private var hovering = false

    var body: some View {
        HStack(spacing: m.space.sm) {
            Image(systemName: "magnifyingglass")
                .font(.dm(11, weight: .semibold))
                .foregroundStyle(Color.dmMuted)
            Text(verbatim: "Go to session or workspace")
                .font(.dm(12.5))
                .foregroundStyle(Color.dmMuted)
                .lineLimit(1)
            Spacer(minLength: 0)
            DMKeyCap(key: "⌘K")
        }
        .padding(.horizontal, m.pt(10))
        .frame(height: m.pt(32))
        .background(
            RoundedRectangle(cornerRadius: m.pt(9), style: .continuous)
                .fill(hovering ? Color.dmHover : Color.dmContentBg))
        .overlay(
            RoundedRectangle(cornerRadius: m.pt(9), style: .continuous)
                .strokeBorder(Color.dmDivider, lineWidth: 1))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { model.showCommandPalette = true }
        .padding(.horizontal, m.space.md)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Go to session or workspace")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.showCommandPalette = true }
    }
}

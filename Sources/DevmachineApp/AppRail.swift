import SwiftUI
import DevmachineCore

struct AppRail: View {
    enum Place: String, CaseIterable {
        case home, sessions, chats, schedule, focus, usage, network, settings

        var title: String {
            switch self {
            case .home: return "Home"
            case .sessions: return "Sessions"
            case .chats: return "Chats"
            case .schedule: return "Schedule"
            case .focus: return "All in one"
            case .usage: return "Usage"
            case .network: return "Network"
            case .settings: return "Settings"
            }
        }

        var systemImage: String {
            switch self {
            case .home: return "house"
            case .sessions: return "chevron.left.forwardslash.chevron.right"
            case .chats: return "bubble.left.and.bubble.right"
            case .schedule: return "clock"
            case .focus: return "rectangle.stack"
            case .usage: return "chart.bar"
            case .network: return "globe"
            case .settings: return "gearshape"
            }
        }

        var shortcut: String? {
            switch self {
            case .sessions: return "⌘1"
            case .chats: return "⌘2"
            case .schedule: return "⌘3"
            case .settings: return "⌘,"
            default: return nil
            }
        }
    }

    static let width: CGFloat = 68

    @EnvironmentObject private var model: AppModel
    @Environment(\.dmMetrics) private var m
    @Environment(\.titlebarHeight) private var titlebarHeight
    @Namespace private var marker
    @State private var lastSession: SidebarItem?

    var body: some View {
        VStack(spacing: m.space.xs) {
            Color.clear.frame(height: max(titlebarHeight, m.pt(28)) + m.space.md
                + (model.sidebarCollapsed ? SidebarTogglePlacement.hit + SidebarTogglePlacement.railGap : 0))
            ForEach([Place.home, .sessions, .chats, .schedule, .focus], id: \.self) { item($0) }
            Spacer(minLength: m.space.lg)
            ForEach(bottomPlaces, id: \.self) { item($0) }
            avatar
                .padding(.top, m.space.sm)
                .padding(.bottom, m.space.lg)
        }
        .frame(width: m.pt(Self.width))
        .frame(maxHeight: .infinity)
        .background(Color.dmSidebarBg)
        .ignoresSafeArea(edges: .top)
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: current)
        .onChange(of: model.selection) { _, selection in
            if let selection { lastSession = selection }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Places")
    }

    private var bottomPlaces: [Place] {
        model.hasCaddyMachine ? [.usage, .network, .settings] : [.usage, .settings]
    }

    var current: Place {
        switch model.activePage {
        case .focus: return .focus
        case .stats: return .usage
        case .subdomains: return .network
        case .setup: return .settings
        case .scheduled: return .schedule
        default: break
        }
        switch model.appMode {
        case .chats: return .chats
        case .schedule: return .schedule
        case .code: return model.selection == nil && model.activePage == nil ? .home : .sessions
        }
    }

    private func select(_ place: Place) {
        switch place {
        case .home: model.goHome()
        case .sessions:
            model.appMode = .code
            model.activePage = nil
            if model.selection == nil {
                model.selection = lastSession ?? FocusStore.shared.sessions.min { $0.rank < $1.rank }?.item
                    ?? model.sidebarWorkspaces.lazy
                        .compactMap { ws in model.sessions(in: ws.alias).first.map { SidebarItem.session(alias: ws.alias, name: $0.name) } }
                        .first
            }
        case .chats: SidebarNav.select(.chats, model: model)
        case .schedule: SidebarNav.select(.schedule, model: model)
        case .focus: model.showPage(.focus)
        case .usage: model.showPage(.stats)
        case .network: model.showPage(.subdomains)
        case .settings: model.showPage(.setup)
        }
    }

    private func item(_ place: Place) -> some View {
        let selected = current == place
        let waits = place == .sessions && model.codeNeedsAttention && !selected
        return RailItem(
            title: place.title, systemImage: place.systemImage, selected: selected, waits: waits,
            marker: marker
        ) { select(place) }
        .dmHelp(place.shortcut.map { "\(place.title) (\($0))" } ?? place.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(place.title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select(place) }
        .demoClickTarget("rail:\(place.rawValue)")
    }

    private var avatar: some View {
        let initial = NSFullUserName().first.map { String($0).uppercased() } ?? "•"
        return Text(verbatim: initial)
            .font(.dm(13, weight: .bold))
            .foregroundStyle(Color.dmOnAccent)
            .frame(width: m.pt(32), height: m.pt(32))
            .background(
                LinearGradient(
                    colors: [Color.dmAccent, Color.dmWarning],
                    startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: m.radius.control + m.pt(3), style: .continuous))
            .accessibilityHidden(true)
    }
}

private struct RailItem: View {
    let title: String
    let systemImage: String
    let selected: Bool
    let waits: Bool
    let marker: Namespace.ID
    let action: () -> Void
    @Environment(\.dmMetrics) private var m
    @State private var hovering = false

    var body: some View {
        VStack(spacing: m.pt(3)) {
            Image(systemName: systemImage)
                .font(.dm(15, weight: .regular))
                .frame(height: m.pt(22), alignment: .bottom)
                .overlay(alignment: .topTrailing) {
                    if waits {
                        Circle()
                            .fill(Color.dmCaution)
                            .frame(width: m.pt(7), height: m.pt(7))
                            .offset(x: m.pt(5), y: -m.pt(2))
                    }
                }
            Text(verbatim: title)
                .font(.dm(10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(selected ? Color.dmInk : hovering ? Color.dmRowText : Color.dmMuted)
        .frame(width: m.pt(56), height: m.pt(52))
        .background {
            RoundedRectangle(cornerRadius: m.pt(12), style: .continuous)
                .fill(selected ? Color.dmActive : hovering ? Color.dmHover : Color.clear)
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: m.pt(12), style: .continuous)
                    .strokeBorder(Color.dmInk.opacity(0.06), lineWidth: 1)
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
            if selected {
                UnevenRoundedRectangle(bottomTrailingRadius: m.pt(3), topTrailingRadius: m.pt(3), style: .continuous)
                    .fill(Color.dmAccent)
                    .frame(width: m.pt(3), height: m.pt(16))
                    .shadow(color: Color.dmAccent.opacity(0.6), radius: 6)
                    .matchedGeometryEffect(id: "rail.marker", in: marker)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: action)
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

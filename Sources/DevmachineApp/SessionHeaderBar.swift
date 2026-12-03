import SwiftUI
import DevmachineCore

struct SessionHeaderBar: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settingsStore: SettingsStore
    @ObservedObject private var readiness = MachineReadinessStore.shared
    @ObservedObject private var transports = RemoteTransportStore.shared
    @Environment(\.dmMetrics) private var m

    let item: SidebarItem

    private var workspace: String {
        switch item {
        case let .session(alias, _): return model.visibleWorkspaces.first { $0.alias == alias }?.name ?? alias
        default: return Workspace.local.name
        }
    }

    private var name: String {
        switch item {
        case let .session(_, name): return name
        case let .localSession(handle, _):
            return model.localSessions.first { $0.handle == handle }?.name ?? handle
        default: return ""
        }
    }

    private var machine: String? {
        if case .session = item { return readiness.machine(forWorkspace: workspace) }
        return Host.current().localizedName
    }

    private var branch: String? {
        switch item {
        case let .session(alias, name): return model.sessions(in: alias).first { $0.name == name }?.indicators?.branch
        case let .localSession(handle, _):
            return model.localSessions.first { $0.handle == handle }.flatMap { model.indicators(for: $0)?.branch }
        default: return nil
        }
    }

    private var transport: (label: String, help: String, tint: Color)? {
        switch item {
        case let .session(alias, name):
            guard let pane = transports.panes[.remote(alias: alias, session: name)] else { return nil }
            switch pane.transport {
            case .mosh?: return ("mosh", pane.badgeHelp, .dmSuccess)
            case .ssh?: return ("ssh", pane.badgeHelp, .dmWarning)
            case nil: return ("connecting", pane.badgeHelp, .dmMuted)
            }
        case .localSession: return ("local", "Runs on this Mac", .dmSuccess)
        default: return nil
        }
    }

    var body: some View {
        HStack(spacing: m.pt(12)) {
            glyph
            VStack(alignment: .leading, spacing: m.pt(2)) {
                Text(verbatim: name).font(.dm(16, weight: .bold)).foregroundStyle(Color.dmInk).lineLimit(1)
                crumb
            }
            .fixedSize()
            CenterTabStrip(embedded: true)
            if let transport {
                HStack(spacing: m.pt(6)) {
                    Circle().fill(transport.tint).frame(width: m.pt(6), height: m.pt(6))
                    Text(verbatim: transport.label).font(.dm(11.5, weight: .semibold))
                }
                .foregroundStyle(transport.tint)
                .padding(.horizontal, m.pt(10))
                .frame(height: m.pt(26))
                .background(transport.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: m.pt(8), style: .continuous))
                .dmHelp(transport.help)
            }
            if case let .session(alias, session) = item {
                DMButton("Share", systemImage: "person.2", variant: .outline, size: .small) { share(alias, session) }
                    .titlebarClick { share(alias, session) }
            }
            DMButton(icon: "xmark", label: "End session") { model.askToEndSession(item) }
                .titlebarClick { model.askToEndSession(item) }
            DMButton(icon: "sidebar.right", label: model.contextCollapsed ? "Show the panel" : "Hide the panel") { togglePanel() }
                .titlebarClick { togglePanel() }
        }
        .padding(.leading, m.pt(16))
        .padding(.trailing, m.pt(10))
        .padding(.vertical, m.pt(10))
    }

    private func share(_ alias: String, _ session: String) {
        model.requestShare(SessionRef(alias: alias, name: session))
    }

    private func togglePanel() {
        withAnimation(.easeInOut(duration: 0.2)) { model.contextCollapsed.toggle() }
    }

    private var glyph: some View {
        let icon = model.harnessBadges(for: item).first.flatMap {
            HarnessIconLibrary.bundled.icon(for: $0.id, style: settingsStore.settings?.harnessIconStyle ?? .color)
        }
        return Group {
            if let icon {
                Image(nsImage: icon.image).resizable().scaledToFit().frame(width: m.pt(18), height: m.pt(18))
            } else {
                Image(systemName: "apple.terminal").font(.dm(15)).foregroundStyle(Color.dmRowText)
            }
        }
        .frame(width: m.pt(34), height: m.pt(34))
        .background(Color.dmActive, in: RoundedRectangle(cornerRadius: m.pt(10), style: .continuous))
    }

    private var crumb: some View {
        HStack(spacing: m.pt(5)) {
            WorkspaceAvatar(name: workspace, size: 16)
            Text(verbatim: workspace)
            if let machine {
                Image(systemName: "chevron.right").font(.dm(8, weight: .bold)).foregroundStyle(Color.dmMuted.opacity(0.7))
                Text(verbatim: machine)
            }
            if let branch {
                Image(systemName: "chevron.right").font(.dm(8, weight: .bold)).foregroundStyle(Color.dmMuted.opacity(0.7))
                Text(verbatim: branch).font(.dm(12, design: .monospaced)).foregroundStyle(Color.dmRowText)
            }
        }
        .font(.dm(12))
        .foregroundStyle(Color.dmMuted)
        .lineLimit(1)
    }
}

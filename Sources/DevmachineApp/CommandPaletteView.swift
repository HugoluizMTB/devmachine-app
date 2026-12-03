import SwiftUI
import DevmachineCore

struct CommandPaletteView: View {
    @Environment(\.dmMetrics) private var m
    @EnvironmentObject var model: AppModel
    @EnvironmentObject private var stats: StatsStore
    @EnvironmentObject private var caddy: CaddyStore
    @EnvironmentObject private var health: HealthCheckStore
    @EnvironmentObject private var savedCommands: RecentCommandStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var filesStore: FilesStore
    @EnvironmentObject private var recents: PaletteRecentsStore
    @EnvironmentObject private var updates: UpdateController
    @Environment(\.harnessSettingsFacade) private var harnessSettingsFacade
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var chats = ChatStore.shared
    @State private var query = ""
    @State private var index = 0
    @FocusState private var focused: Bool

    private var context: PaletteContext {
        var context = PaletteContext()
        context.workspaces = model.visibleWorkspaces
        context.sessions = model.paletteItems()
        context.localSessions = model.localSessions
        context.launchOptions = harnessSettingsFacade.launchOptions(for: settingsStore.settings ?? .empty, on: .remote)
        context.localLaunchOptions = harnessSettingsFacade.launchOptions(
            for: settingsStore.settings ?? .empty, on: .thisMac)
        context.savedCommands = Dictionary(
            uniqueKeysWithValues: model.sidebarWorkspaces.map { ($0.alias, savedCommands.recents(for: $0.alias)) })
        context.machines = stats.machines.map(\.name)
        context.hasCaddyMachine = model.hasCaddyMachine
        context.subdomainsMachine = caddy.dnsMachine ?? stats.machines.first?.name
        context.currentTerminal = model.currentTerminalKind
        context.endableSession = model.endableSession
        context.currentWorkspaceAlias = model.currentWorkspaceAlias
        context.activePage = model.activePage
        context.detached = DetachedPlaces.shared.detached
        context.homePages = HomeBoardController.shared.pages
        context.currentHome = HomeBoardController.shared.current
        context.cliUpdate = updates.cliNotice
        context.chats = chats.visibleChats
        context.chatSettings = chats.settings
        context.chatConfig = chats.config
        context.chatWorkspaces = chats.workspaces
        context.cliLogExists = LogFiles.shared.cliLogExists
        context.historyExists = LogFiles.shared.historyExists
        context.previewTargets = PreviewTargetsStore.shared.knownTargets().map {
            PalettePreviewGroup(place: $0.place, targets: $0.targets)
        }
        return context
    }

    private var sections: [PaletteSection] {
        let context = context
        return PaletteRanker.sections(
            CommandRegistry.commands(in: context), query: query, mru: recents.mru,
            currentWorkspace: context.currentWorkspace?.name, inChats: model.appMode == .chats)
    }

    private var dispatcher: PaletteDispatcher {
        PaletteDispatcher(
            model: model, stats: stats, sites: caddy, health: health, savedCommands: savedCommands,
            updates: updates, recents: recents,
            system: AppPaletteSystem(openFiles: { alias in
                filesStore.open(.host(alias: alias))
                openWindow(id: "files")
            }))
    }

    var body: some View {
        let sections = sections
        let flat = sections.flatMap(\.commands)
        let shape = RoundedRectangle(cornerRadius: m.pt(18), style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: m.pt(10)) {
                DMSearchField(
                    prompt: "Type a command, a session or a page", text: $query, focus: $focused,
                    fontSize: 16, iconSize: 14, spacing: 10, iconColor: .secondary)
                .onSubmit { run(flat) }
                DMKeyCap(key: "esc")
            }
            .padding(.horizontal, m.pt(16))
            .frame(height: m.pt(54))
            Rectangle().fill(Color.dmDivider).frame(height: 1)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if flat.isEmpty {
                            Text(verbatim: "Nothing matches.")
                                .font(.dm(13))
                                .foregroundStyle(Color.dmMuted)
                                .frame(maxWidth: .infinity)
                                .padding(m.pt(26))
                        }
                        ForEach(sections) { section in
                            Text(verbatim: section.category.title.uppercased())
                                .font(.dm(11, weight: .semibold))
                                .kerning(0.5)
                                .foregroundStyle(Color.dmMuted.opacity(0.7))
                                .padding(.horizontal, m.pt(10))
                                .padding(.top, m.pt(12))
                                .padding(.bottom, m.pt(4))
                            ForEach(section.commands) { command in
                                let position = flat.firstIndex { $0.id == command.id } ?? 0
                                row(command, selected: position == index)
                                    .id(command.id)
                                    .onTapGesture { dispatcher.perform(command) }
                            }
                        }
                    }
                    .padding(.horizontal, m.pt(8))
                    .padding(.bottom, m.pt(8))
                }
                .frame(maxHeight: m.pt(430))
                .onChange(of: index) { _, new in
                    if new < flat.count { withAnimation { proxy.scrollTo(flat[new].id) } }
                }
            }
            Rectangle().fill(Color.dmDivider).frame(height: 1)
            HStack(spacing: m.pt(14)) {
                footerHint(["↑", "↓"], "move")
                footerHint(["↵"], "open")
                footerHint(["⌘", "P"], "find file")
                Spacer(minLength: 0)
            }
            .padding(.horizontal, m.pt(14))
            .frame(height: m.pt(38))
            .background(Color.dmInk.opacity(0.02))
        }
        .frame(width: m.pt(560))
        .background(Color.dmRaised, in: shape)
        .overlay(shape.strokeBorder(Color.dmInk.opacity(0.09), lineWidth: 1))
        .clipShape(shape)
        .shadow(color: Color.dmShade.opacity(0.6), radius: m.pt(40), y: m.pt(20))
        .task { await chats.refresh() }
        .onAppear {
            focused = true
            index = 0
            query = DemoSnapshots.paletteInitialQuery
        }
        .onChange(of: query) { _, _ in index = 0 }
        .onKeyPress(.downArrow) { index = min(index + 1, max(flat.count - 1, 0)); return .handled }
        .onKeyPress(.upArrow) { index = max(index - 1, 0); return .handled }
        .onKeyPress(.return) { run(flat); return .handled }
        .onKeyPress(.escape) { model.showCommandPalette = false; return .handled }
    }

    private func footerHint(_ keys: [String], _ label: String) -> some View {
        HStack(spacing: m.pt(4)) {
            ForEach(keys, id: \.self) { DMKeyCap(key: $0) }
            Text(verbatim: label)
        }
        .font(.dm(11.5))
        .foregroundStyle(Color.dmMuted.opacity(0.8))
    }

    private func row(_ command: PaletteCommand, selected: Bool) -> some View {
        HStack(spacing: m.pt(10)) {
            icon(command)
                .frame(width: m.pt(26), height: m.pt(26))
                .background(selected ? Color.dmAccent : Color.dmActive, in: RoundedRectangle(cornerRadius: m.pt(7), style: .continuous))
                .environment(\.paletteRowSelected, selected)
            Text(verbatim: command.title)
                .font(.dm(13, weight: .medium))
                .foregroundStyle(Color.dmInk)
                .lineLimit(1)
                .layoutPriority(1)
            Text(verbatim: command.subtitle)
                .font(.dm(12))
                .foregroundStyle(Color.dmMuted.opacity(0.75))
                .lineLimit(1)
            Spacer(minLength: m.space.md)
            if let badge = command.badgeText {
                DMPill(text: badge, color: Color.dmAccent)
            }
            if let shortcut = command.shortcut {
                HStack(spacing: m.pt(3)) {
                    ForEach(Array(Self.keys(shortcut).enumerated()), id: \.offset) { DMKeyCap(key: $0.element) }
                }
            }
        }
        .padding(.horizontal, m.pt(10))
        .frame(height: m.pt(38))
        .background(selected ? Color.dmAccent.opacity(0.10) : Color.clear,
                    in: RoundedRectangle(cornerRadius: m.pt(9), style: .continuous))
        .contentShape(Rectangle())
    }

    static func keys(_ shortcut: String) -> [String] {
        let modifiers: Set<Character> = ["⌘", "⌥", "⇧", "⌃"]
        var keys: [String] = []
        var rest = ""
        for character in shortcut {
            if modifiers.contains(character), rest.isEmpty { keys.append(String(character)) } else { rest.append(character) }
        }
        if !rest.isEmpty { keys.append(rest) }
        return keys
    }

    @ViewBuilder
    private func icon(_ command: PaletteCommand) -> some View {
        if let harness = command.harness {
            ChatHarnessGlyph(harness: harness, size: 13)
        } else if command.category == .session || command.action.opensSession {
            HStack(spacing: m.pt(3)) {
                if command.badges.isEmpty {
                    Image(systemName: "circle")
                        .foregroundStyle(Color.dmMuted)
                } else {
                    ForEach(command.badges) { badge in
                        Image(systemName: badge.systemImage)
                            .foregroundStyle(badge.color)
                            .help(badge.helpText)
                    }
                }
            }
            .font(.dm(7))
        } else {
            PaletteIcon(systemImage: command.systemImage)
        }
    }

    private func run(_ flat: [PaletteCommand]) {
        guard index < flat.count else { return }
        dispatcher.perform(flat[index])
    }
}

private extension PaletteAction {
    var opensSession: Bool {
        if case .openSession = self { return true }
        return false
    }
}

private struct PaletteRowSelectedKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var paletteRowSelected: Bool {
        get { self[PaletteRowSelectedKey.self] }
        set { self[PaletteRowSelectedKey.self] = newValue }
    }
}

private struct PaletteIcon: View {
    let systemImage: String
    @Environment(\.paletteRowSelected) private var selected
    @Environment(\.dmMetrics) private var m

    var body: some View {
        Image(systemName: systemImage)
            .font(.dm(12.5))
            .foregroundStyle(selected ? Color.dmOnAccent : Color.dmMuted)
    }
}

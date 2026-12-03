import SwiftUI
import Charts
import DevmachineCore
import HarnessUsageKit

@MainActor
final class LoadHistory: ObservableObject {
    static let shared = LoadHistory()
    @Published private(set) var points: [String: [Double]] = [:]
    private var stamps: [String: String] = [:]

    func record(_ machine: String, snapshot: StatsSnapshot?) {
        guard let snapshot, stamps[machine] != snapshot.collectedAt else { return }
        stamps[machine] = snapshot.collectedAt
        var list = points[machine] ?? []
        list.append(snapshot.load.load1)
        if list.count > 40 { list.removeFirst(list.count - 40) }
        points[machine] = list
    }
}

struct HomeDashboard: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var stats: StatsStore
    @EnvironmentObject private var usage: HarnessUsageStore
    @EnvironmentObject private var caddy: CaddyStore
    @ObservedObject private var focus = FocusStore.shared
    @ObservedObject private var scheduled = ScheduledStore.shared
    @ObservedObject private var readiness = MachineReadinessStore.shared
    @ObservedObject private var history = LoadHistory.shared
    @ObservedObject private var layout = HomeLayout.shared
    @Environment(\.dmMetrics) private var m
    @State private var prompt = ""

    private var gap: CGFloat { m.pt(12) }

    var body: some View {
        ZStack {
            WallpaperBackground()
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: m.pt(20)) {
                header
                GeometryReader { proxy in bento(proxy.size) }
            }
            .padding([.horizontal, .top], m.pt(28))
            .padding(.bottom, m.pt(64))
        }
        .onAppear {
            focus.begin(model: model)
            stats.start()
            usage.beginObserving()
            usage.refresh()
            scheduled.appear()
            caddy.appearForMap()
        }
        .onDisappear {
            focus.end()
            usage.endObserving()
        }
        .onChange(of: stats.states, initial: true) { _, states in
            for (name, state) in states { history.record(name, snapshot: state.snapshot) }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: m.pt(24)) {
            VStack(alignment: .leading, spacing: m.pt(6)) {
                Text(verbatim: "\(Self.partOfDay()), \(Self.firstName)")
                    .font(.dm(30, weight: .bold))
                    .foregroundStyle(Color.dmInk)
                summaryLine
                if layout.shows(.summary) {
                    summaryPills.padding(.top, m.pt(6)).homeEditable(.summary)
                }
            }
            Spacer(minLength: 0)
            if layout.shows(.clock) { clock.homeEditable(.clock) }
        }
    }

    private static var firstName: String {
        NSFullUserName().split(separator: " ").first.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? ""
    }

    private var summaryLine: Text {
        let asking = focus.cards.count
        let working = focus.workingCount
        let ended = SessionTurnTracker.shared.ended.count
        var parts: [Text] = []
        if asking > 0 {
            parts.append(Text(verbatim: "\(asking) session\(asking == 1 ? "" : "s") need\(asking == 1 ? "s" : "") you")
                .foregroundColor(Color.dmCalm(.caution)).fontWeight(.semibold))
        }
        if working > 0 { parts.append(Text(verbatim: "\(working) \(working == 1 ? "is" : "are") working")) }
        if ended > 0 { parts.append(Text(verbatim: "\(ended) turn\(ended == 1 ? "" : "s") ended since you looked")) }
        if parts.isEmpty { parts.append(Text(verbatim: "Nothing needs you right now")) }
        return parts.enumerated().reduce(Text(verbatim: "")) { acc, item in
            acc + (item.offset == 0 ? Text(verbatim: "") : Text(verbatim: ", ")) + item.element
        }
        .font(.dm(14))
        .foregroundColor(Color.dmMuted)
    }

    static func partOfDay(_ date: Date = .now) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private func span(_ count: Int, _ column: CGFloat) -> CGFloat {
        column * CGFloat(count) + gap * CGFloat(count - 1)
    }

    @ViewBuilder
    private func bento(_ size: CGSize) -> some View {
        let column = (size.width - gap * 3) / 4
        let rowA = layout.shows(.machines)
        let rowB = layout.shows(.agents) || layout.shows(.prompt)
        let rowC = layout.shows(.sessions) || layout.shows(.apps)
        let rows = [rowA, rowB, rowC].filter { $0 }.count
        let free = size.height - gap * CGFloat(max(rows - 1, 0))
        let heightA = rowA ? min(max(free * 0.42, m.pt(190)), m.pt(300)) : 0
        let heightB = rowB ? min(max(free * 0.26, m.pt(118)), m.pt(190)) : 0
        let heightC = rowC ? max(free - heightA - heightB, m.pt(96)) : 0
        VStack(alignment: .leading, spacing: gap) {
            if rowA { machinesRow(column).frame(height: heightA) }
            if rowB { agentsRow(column).frame(height: heightB) }
            if rowC { sessionsRow(column, height: heightC).frame(height: heightC) }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private func machinesRow(_ column: CGFloat) -> some View {
        let shown = Array(stats.machines.prefix(4))
        return HStack(spacing: gap) {
            ForEach(shown) { machine in
                MachineCard(
                    name: machine.name,
                    address: machine.firstAddress,
                    state: stats.states[machine.name],
                    points: history.points[machine.name] ?? [],
                    workspaces: model.visibleWorkspaces.filter { readiness.machine(forWorkspace: $0.name) == machine.name }.count
                ) { model.showPage(.stats) }
                .frame(width: column)
            }
            if shown.count < 4 {
                addMachine.frame(width: span(4 - shown.count, column))
            }
        }
        .homeEditable(.machines)
    }

    private var addMachine: some View {
        Button { model.showPage(.addMachine) } label: {
            VStack(spacing: m.pt(8)) {
                Image(systemName: "plus").font(.dm(16, weight: .semibold))
                Text(verbatim: "Add a machine").font(.dm(12.5, weight: .medium))
            }
            .foregroundStyle(Color.dmMuted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .liquidGlass(radius: m.pt(22), interactive: true)
    }

    private var harnesses: [HarnessUsageState] { usage.states.filter { $0.snapshot != nil } }

    private func agentsRow(_ column: CGFloat) -> some View {
        let promptSpan = layout.shows(.prompt) ? 1 : 0
        let agentSpan = layout.shows(.agents) ? 4 - promptSpan : 0
        let spans: [Int] = harnesses.count >= 2 ? [agentSpan - 1, 1] : [agentSpan]
        return HStack(spacing: gap) {
            if agentSpan > 0 {
                HStack(spacing: gap) {
                    if harnesses.isEmpty {
                        HomeWidget(title: "Coding agents", detail: nil) {
                            Text(verbatim: "No coding agent is logged in on this Mac.")
                                .font(.dm(12.5)).foregroundStyle(Color.dmMuted)
                        }
                        .frame(width: span(agentSpan, column))
                    }
                    ForEach(Array(harnesses.prefix(spans.count).enumerated()), id: \.element.harnessID) { index, state in
                        UsageCard(state: state, compact: spans[index] >= 2)
                            .frame(width: span(spans[index], column))
                    }
                }
                .homeEditable(.agents)
            }
            if promptSpan > 0 {
                quickPrompt.frame(width: column).homeEditable(.prompt)
            }
        }
    }

    private var orderedSessions: [FocusSession] {
        focus.sessions.sorted { $0.rank < $1.rank }
    }

    private func sessionsRow(_ column: CGFloat, height: CGFloat) -> some View {
        let appsSpan = layout.shows(.apps) ? 1 : 0
        let tileSpan = layout.shows(.sessions) ? 4 - appsSpan : 0
        let tiles = Array(orderedSessions.prefix(tileSpan))
        return HStack(spacing: gap) {
            if tileSpan > 0 {
                HStack(spacing: gap) {
                    ForEach(tiles) { session in
                        SessionTile(session: session, ended: SessionTurnTracker.shared.ended.contains(session.trackerKey)) {
                            if case .asking = session.state { model.showPage(.focus) } else { model.selection = session.item; model.activePage = nil }
                        }
                    }
                    if tiles.count < tileSpan {
                        allInOne
                    }
                }
                .frame(width: span(tileSpan, column))
                .homeEditable(.sessions)
            }
            if appsSpan > 0 {
                publishedApps(height: height).frame(width: column).homeEditable(.apps)
            }
        }
    }

    private var allInOne: some View {
        Button { model.showPage(.focus) } label: {
            VStack(spacing: m.pt(8)) {
                Image(systemName: "rectangle.stack").font(.dm(16))
                Text(verbatim: focus.sessions.isEmpty ? "No sessions yet" : "All in one").font(.dm(12.5, weight: .medium))
            }
            .foregroundStyle(Color.dmMuted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .liquidGlass(radius: m.pt(22), interactive: true)
    }

    private var clock: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .trailing, spacing: m.pt(0)) {
                Text(context.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                    .font(.dm(64, weight: .light))
                    .monospacedDigit()
                    .kerning(-2.5)
                    .foregroundStyle(Color.dmInk)
                Text(context.date, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.dm(14))
                    .foregroundStyle(Color.dmMuted)
                if let next = nextTask, let date = next.task.nextRunAt {
                    Text("Next: \(next.task.name), \(date, format: .relative(presentation: .named))")
                        .font(.dm(12))
                        .foregroundStyle(Color.dmMuted.opacity(0.8))
                        .padding(.top, m.pt(4))
                        .onTapGesture { model.showPage(.scheduled) }
                }
            }
        }
    }

    private var summaryPills: some View {
        HStack(spacing: m.pt(6)) {
            let asking = focus.cards.count
            if asking > 0 { pill("\(asking) waiting for you", highlighted: true) { model.showPage(.focus) } }
            if focus.workingCount > 0 { pill("\(focus.workingCount) working") { model.showPage(.focus) } }
            let ended = SessionTurnTracker.shared.ended.count
            if ended > 0 { pill("\(ended) turn\(ended == 1 ? "" : "s") ended") { model.showPage(.focus) } }
        }
    }

    private func pill(_ text: String, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Text(verbatim: text)
            .font(.dm(12, weight: .semibold))
            .foregroundStyle(highlighted ? Color.dmCalm(.caution) : Color.dmRowText)
            .padding(.horizontal, m.pt(12))
            .frame(height: m.pt(28))
            .liquidGlass(radius: m.pt(14), tint: highlighted ? Color.dmAccent.opacity(0.18) : nil, interactive: true)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }

    private var nextTask: (task: ScheduledTask, workspace: String)? {
        scheduled.workspaces
            .flatMap { ws in ws.tasks.map { (task: $0, workspace: ws.name) } }
            .filter { $0.task.nextRunAt != nil && !$0.task.paused }
            .min { ($0.task.nextRunAt ?? .distantFuture) < ($1.task.nextRunAt ?? .distantFuture) }
    }

    private var quickPrompt: some View {
        let card = focus.cards.first
        return HomeWidget(title: "Quick prompt", detail: card.map { "to \($0.session.name)" }) {
            Spacer(minLength: 0)
            if card != nil {
                HStack(spacing: m.space.sm) {
                    TextField("Type to the session…", text: $prompt)
                        .textFieldStyle(.plain)
                        .font(.dm(13))
                        .onSubmit(send)
                    DMKeyCap(key: "↵")
                }
                .padding(.horizontal, m.pt(14))
                .frame(height: m.pt(36))
                .background(Color.dmInk.opacity(0.06), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.dmInk.opacity(0.08), lineWidth: 1))
            } else {
                VStack(spacing: m.pt(6)) {
                    Image(systemName: "checkmark.circle").font(.dm(18)).foregroundStyle(Color.dmMuted.opacity(0.7))
                    Text(verbatim: "No session is asking you anything.")
                        .font(.dm(12.5)).foregroundStyle(Color.dmMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
        }
    }

    private func send() {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let card = focus.cards.first else { return }
        focus.reply(text, to: card)
        prompt = ""
    }

    private var sites: [SubdomainRow] {
        caddy.sitesByMachine.values.flatMap(\.rows)
    }

    private func publishedApps(height: CGFloat) -> some View {
        let rows = max(1, Int((height - m.pt(58)) / m.pt(26)))
        return HomeWidget(title: "Published apps", detail: sites.isEmpty ? nil : "\(sites.count) up") {
            if sites.isEmpty {
                Text(verbatim: "Nothing published yet.").font(.dm(12.5)).foregroundStyle(Color.dmMuted)
            }
            VStack(spacing: 0) {
                ForEach(sites.prefix(rows)) { row in
                    HStack(spacing: m.space.sm) {
                        Circle().fill(Color.dmCalm(.success)).frame(width: m.pt(6), height: m.pt(6))
                        Text(verbatim: row.site.host.split(separator: ".").first.map(String.init) ?? row.site.host)
                            .font(.dm(12, design: .monospaced))
                            .foregroundStyle(Color.dmRowText)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let ws = row.resolvedWorkspace {
                            Text(verbatim: ws).font(.dm(11)).foregroundStyle(Color.dmMuted.opacity(0.7)).lineLimit(1)
                        }
                    }
                    .frame(height: m.pt(26))
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.showPage(.subdomains) }
    }
}

extension FocusSession {
    var trackerKey: String {
        switch item {
        case let .session(alias, name): return "\(alias)/\(name)"
        case let .localSession(name, _): return "local/\(name)"
        default: return id
        }
    }
}

struct HomeWidget<Content: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let content: () -> Content
    @Environment(\.dmMetrics) private var m

    var body: some View {
        VStack(alignment: .leading, spacing: m.pt(8)) {
            HStack {
                Text(verbatim: title).font(.dm(13, weight: .semibold)).foregroundStyle(Color.dmInk)
                Spacer()
                if let detail { Text(verbatim: detail).font(.dm(11.5)).foregroundStyle(Color.dmMuted) }
            }
            content()
        }
        .padding(m.pt(16))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liquidGlass(radius: m.pt(22))
    }
}

private struct MachineCard: View {
    let name: String
    let address: String?
    let state: MachineStatsState?
    let points: [Double]
    let workspaces: Int
    let details: () -> Void
    @Environment(\.dmMetrics) private var m
    @State private var hovering = false

    private var snapshot: StatsSnapshot? { state?.snapshot }
    private var warns: Bool {
        guard let snapshot else { return state?.errorText != nil }
        return snapshot.memory.usedBytes * 100 / max(snapshot.memory.totalBytes, 1) > 65
    }
    private var tint: Color { warns ? .dmCalm(.warning) : .dmCalm(.info) }

    var body: some View {
        VStack(alignment: .leading, spacing: m.pt(12)) {
            HStack(spacing: m.pt(10)) {
                Image(systemName: "server.rack")
                    .font(.dm(13))
                    .foregroundStyle(Color.dmRowText)
                    .frame(width: m.pt(30), height: m.pt(30))
                    .background(Color.dmActive, in: RoundedRectangle(cornerRadius: m.pt(9), style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name).font(.dm(13.5, weight: .semibold)).foregroundStyle(Color.dmInk).lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let address {
                        Text(verbatim: address).font(.dm(11)).foregroundStyle(Color.dmMuted).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Circle().fill(state?.errorText != nil ? Color.dmCalm(.danger) : warns ? Color.dmCalm(.warning) : Color.dmCalm(.success))
                    .frame(width: m.pt(8), height: m.pt(8))
            }
            if let snapshot {
                VStack(alignment: .leading, spacing: m.pt(6)) {
                    Text(verbatim: "LOAD 1M").font(.dm(10.5, weight: .semibold)).kerning(0.4).foregroundStyle(Color.dmMuted.opacity(0.7))
                    HStack(alignment: .firstTextBaseline, spacing: m.pt(6)) {
                        Text(verbatim: Self.decimal(snapshot.load.load1)).font(.dm(24, weight: .bold)).foregroundStyle(Color.dmInk)
                        Text(verbatim: "5m \(Self.decimal(snapshot.load.load5)) · 15m \(Self.decimal(snapshot.load.load15))")
                            .font(.dm(11.5)).foregroundStyle(Color.dmMuted).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    LoadSparkline(points: points.count < 3 ? [snapshot.load.load15, snapshot.load.load5, snapshot.load.load1] : points, tint: tint)
                        .frame(minHeight: m.pt(14), maxHeight: .infinity)
                }
                HStack(spacing: m.pt(14)) {
                    capacity("RAM", used: snapshot.memory.usedBytes, total: snapshot.memory.totalBytes,
                             big: "\(snapshot.memory.usedBytes * 100 / max(snapshot.memory.totalBytes, 1))%",
                             small: "\(Self.gb(snapshot.memory.usedBytes)) of \(Self.gb(snapshot.memory.totalBytes))")
                    capacity("Disk used", used: snapshot.disk.usedBytes, total: snapshot.disk.usedBytes + snapshot.disk.availableBytes,
                             big: "\(Self.gb(snapshot.disk.availableBytes)) free",
                             small: "of \(Self.gb(snapshot.disk.usedBytes + snapshot.disk.availableBytes))")
                }
            } else if let error = state?.errorText {
                VStack(alignment: .leading, spacing: m.pt(4)) {
                    Text(verbatim: error.contains("not installed") ? "No stats yet" : "Unreachable")
                        .font(.dm(15, weight: .semibold)).foregroundStyle(Color.dmInk)
                    Text(verbatim: error.contains("not installed") ? "The devmachine-app package is not installed on it." : Self.firstSentence(error))
                        .font(.dm(12)).foregroundStyle(Color.dmMuted).lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .help(error)
            } else {
                DMSkeleton { DMSkeletonText(size: 24, width: .fixed(80)) }
            }
            Spacer(minLength: 0)
            HStack(spacing: m.pt(4)) {
                Text(verbatim: "\(workspaces) workspace\(workspaces == 1 ? "" : "s")").font(.dm(11.5)).foregroundStyle(Color.dmMuted)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.dm(10, weight: .semibold))
                    .foregroundStyle(Color.dmMuted.opacity(hovering ? 1 : 0.5))
            }
        }
        .padding(m.pt(14))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liquidGlass(radius: m.pt(22), interactive: true)
        .offset(y: hovering ? -2 : 0)
        .animation(.easeOut(duration: 0.18), value: hovering)
        .onHover { hovering = $0 }
        .contentShape(Rectangle())
        .onTapGesture(perform: details)
    }

    private func capacity(_ label: String, used: Int64, total: Int64, big: String, small: String) -> some View {
        let share = total > 0 ? Double(used) / Double(total) : 0
        return VStack(alignment: .leading, spacing: m.pt(4)) {
            Text(verbatim: label.uppercased()).font(.dm(10.5, weight: .semibold)).kerning(0.5).foregroundStyle(Color.dmMuted.opacity(0.7))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.dmInk.opacity(0.08))
                    Capsule().fill(share > 0.65 ? Color.dmCalm(.warning) : Color.dmInk.opacity(0.45))
                        .frame(width: proxy.size.width * share)
                }
            }
            .frame(height: m.pt(4))
            Text(verbatim: big).font(.dm(15, weight: .semibold)).foregroundStyle(Color.dmInk).lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: small).font(.dm(11)).foregroundStyle(Color.dmMuted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func firstSentence(_ text: String) -> String {
        text.split(separator: ".", maxSplits: 1).first.map { String($0) + "." } ?? text
    }

    static func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)))
    }

    static func gb(_ bytes: Int64) -> String {
        let value = Double(bytes) / 1_073_741_824
        return value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0))) + " GB"
    }
}

struct LoadSparkline: View {
    let points: [Double]
    let tint: Color

    var body: some View {
        let top = (points.max() ?? 1) * 1.18
        let bottom = (points.min() ?? 0) * 0.6
        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { index, value in
                AreaMark(x: .value("t", index), yStart: .value("base", bottom), yEnd: .value("load", value))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("t", index), y: .value("load", value))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.catmullRom)
            }
            if let last = points.last {
                PointMark(x: .value("t", points.count - 1), y: .value("load", last))
                    .foregroundStyle(tint)
                    .symbolSize(28)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: bottom...max(top, bottom + 0.01))
        .chartLegend(.hidden)
    }
}

private struct UsageCard: View {
    let state: HarnessUsageState
    let compact: Bool
    @Environment(\.dmMetrics) private var m

    static func plan(_ raw: String) -> String {
        let words = raw.split(separator: "_").filter { !["default", "claude", "codex"].contains($0.lowercased()) }
        let text = words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        return text.isEmpty ? raw : text
    }

    static func resets(_ raw: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: raw) else { return raw.isEmpty ? "" : "Resets \(raw)" }
        return "Resets " + date.formatted(.relative(presentation: .named))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: m.pt(12)) {
            HStack(spacing: m.pt(8)) {
                if let icon = HarnessIconLibrary.bundled.icon(for: HarnessID(rawValue: state.harnessID), style: .color) {
                    Image(nsImage: icon.image).resizable().scaledToFit().frame(width: m.pt(18), height: m.pt(18))
                }
                Text(verbatim: HarnessRegistry.builtIn.adapter(for: HarnessID(rawValue: state.harnessID))?.descriptor.title ?? state.harnessID)
                    .font(.dm(13.5, weight: .semibold)).foregroundStyle(Color.dmInk)
                    .lineLimit(1).minimumScaleFactor(0.85)
                if let plan = state.snapshot?.planName {
                    Text(verbatim: Self.plan(plan).uppercased())
                        .font(.dm(10, weight: .semibold)).kerning(0.5)
                        .foregroundStyle(Color.dmMuted)
                        .padding(.horizontal, m.pt(6))
                        .frame(height: m.pt(18))
                        .background(Color.dmBand, in: RoundedRectangle(cornerRadius: m.pt(5), style: .continuous))
                }
                Spacer(minLength: 0)
            }
            if let top = (state.snapshot?.blocks ?? []).max(by: { $0.percent < $1.percent }) {
                VStack(alignment: .leading, spacing: m.pt(2)) {
                    Text(verbatim: "\(top.percent)%")
                        .font(.dm(30, weight: .semibold)).monospacedDigit().kerning(-0.5)
                        .foregroundStyle(top.percent > 65 ? Color.dmCalm(.warning) : Color.dmInk)
                    Text(verbatim: top.label)
                        .font(.dm(12)).foregroundStyle(Color.dmMuted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if compact {
                HStack(alignment: .top, spacing: m.pt(16)) {
                    ForEach(state.snapshot?.blocks ?? []) { block in
                        VStack(alignment: .leading, spacing: m.pt(4)) {
                            HStack(alignment: .firstTextBaseline, spacing: m.pt(6)) {
                                Text(verbatim: block.label).font(.dm(12)).foregroundStyle(Color.dmRowText).lineLimit(1)
                                Spacer(minLength: 0)
                                Text(verbatim: "\(block.percent)%").font(.dm(12.5, weight: .semibold)).foregroundStyle(Color.dmInk)
                            }
                            bar(block.percent)
                            Text(verbatim: Self.resets(block.resets)).font(.dm(10.5)).foregroundStyle(Color.dmMuted)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                ForEach(state.snapshot?.blocks ?? []) { block in
                    VStack(alignment: .leading, spacing: m.pt(5)) {
                        HStack(alignment: .firstTextBaseline, spacing: m.pt(8)) {
                            Text(verbatim: block.label).font(.dm(12.5)).foregroundStyle(Color.dmRowText).lineLimit(1)
                            Spacer(minLength: 0)
                            Text(verbatim: Self.resets(block.resets)).font(.dm(11)).foregroundStyle(Color.dmMuted).lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Text(verbatim: "\(block.percent)%").font(.dm(12.5, weight: .semibold)).foregroundStyle(Color.dmInk)
                        }
                        bar(block.percent)
                    }
                }
            }
        }
        .padding(m.pt(16))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if let date = state.refreshedAt {
                Text(date, format: .relative(presentation: .named))
                    .font(.dm(11)).foregroundStyle(Color.dmMuted.opacity(0.7))
                    .lineLimit(1)
                    .padding(m.pt(16))
            }
        }
        .liquidGlass(radius: m.pt(22))
    }

    private func bar(_ percent: Int) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.dmActive)
                Capsule().fill(percent > 65 ? Color.dmCalm(.warning) : Color.dmInk.opacity(0.45))
                    .frame(width: proxy.size.width * Double(min(percent, 100)) / 100)
            }
        }
        .frame(height: m.pt(8))
    }
}

private struct SessionTile: View {
    let session: FocusSession
    let ended: Bool
    let open: () -> Void
    @Environment(\.dmMetrics) private var m

    private static let rules = CharacterSet(charactersIn: "│┃┆┊└┌┐┘├┤┬┴┼─━═║╭╮╯╰■□●○◆◇▌▐█▏▕⎿❯›>✻✶✳✢·•|[]…-_=+*#~^`")

    private var statusTint: Color {
        switch state {
        case .asking: return .dmCalm(.caution)
        case .running: return .dmCalm(.info)
        case .ended: return .dmCalm(.success)
        case .idle: return Color.dmMuted.opacity(0.7)
        }
    }

    private var state: SessionRowState {
        switch session.state {
        case .asking: return .asking
        case .working: return .running
        case .idle: return ended ? .ended : .idle
        }
    }

    private var line: String {
        if case let .asking(ask) = session.state, !ask.question.isEmpty { return ask.question }
        return session.transcript.reversed()
            .map { $0.trimmingCharacters(in: Self.rules.union(.whitespaces)) }
            .first { $0.unicodeScalars.filter(CharacterSet.letters.contains).count >= 4 } ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: m.pt(10)) {
            HStack(spacing: m.pt(8)) {
                WorkspaceAvatar(name: session.workspace, size: 22)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: session.name).font(.dm(13.5, weight: .semibold)).foregroundStyle(Color.dmInk)
                        .lineLimit(1).truncationMode(.middle)
                    Text(verbatim: session.workspace).font(.dm(11)).foregroundStyle(Color.dmMuted).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let label = state.label {
                    HStack(spacing: m.pt(5)) {
                        Circle().fill(statusTint).frame(width: m.pt(6), height: m.pt(6))
                        Text(verbatim: label).font(.dm(11, weight: .semibold)).foregroundStyle(statusTint)
                    }
                    .padding(.horizontal, m.pt(8))
                    .frame(height: m.pt(22))
                    .background(statusTint.opacity(0.12), in: Capsule())
                }
            }
            Text(verbatim: line.isEmpty ? "No output yet" : line)
                .font(.dm(12.5))
                .foregroundStyle(line.isEmpty ? Color.dmMuted.opacity(0.7) : Color.dmRowText)
                .lineSpacing(m.pt(2))
                .lineLimit(4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(m.pt(16))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liquidGlass(radius: m.pt(22), tint: state == .asking ? Color.dmAccent.opacity(0.14) : nil, interactive: true)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }
}

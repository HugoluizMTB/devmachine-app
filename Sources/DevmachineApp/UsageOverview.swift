import SwiftUI
import DevmachineCore

struct UsageOverview: View {
    @EnvironmentObject private var stats: StatsStore
    @ObservedObject private var history = LoadHistory.shared
    @Environment(\.dmMetrics) private var m
    @State private var detail: String?

    var body: some View {
        Group {
            if let detail {
                VStack(alignment: .leading, spacing: 0) {
                    DMButton("All machines", systemImage: "chevron.left", variant: .ghost, size: .small) {
                        withAnimation(.easeOut(duration: 0.2)) { self.detail = nil }
                    }
                    .padding(.horizontal, m.pt(18))
                    .padding(.top, m.pt(14))
                    StatsView()
                }
                .onAppear { stats.select(detail) }
            } else {
                overview
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.dmContentBg)
        .onAppear { stats.start() }
        .onChange(of: stats.states, initial: true) { _, states in
            for (name, state) in states { history.record(name, snapshot: state.snapshot) }
        }
    }

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: m.pt(16)) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: m.pt(4)) {
                        Text(verbatim: "Usage").font(.dm(26, weight: .bold)).foregroundStyle(Color.dmInk)
                        Text(verbatim: "Load, memory and disk of every machine, read over ssh every minute.")
                            .font(.dm(13)).foregroundStyle(Color.dmMuted)
                    }
                    Spacer()
                    DMIconButton(systemImage: "arrow.clockwise", size: DMMetrics.baseFontSize, tint: nil) { stats.refresh() }
                        .dmHelp("Refresh")
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: m.pt(12)), GridItem(.flexible(), spacing: m.pt(12))], spacing: m.pt(12)) {
                    ForEach(stats.machines) { machine in
                        UsageMachineCard(
                            name: machine.name, address: machine.firstAddress, state: stats.states[machine.name],
                            points: history.points[machine.name] ?? []
                        ) { withAnimation(.easeOut(duration: 0.2)) { detail = machine.name } }
                    }
                }
            }
            .padding(m.pt(26))
        }
    }
}

private struct UsageMachineCard: View {
    let name: String
    let address: String?
    let state: MachineStatsState?
    let points: [Double]
    let details: () -> Void
    @Environment(\.dmMetrics) private var m

    var body: some View {
        VStack(alignment: .leading, spacing: m.pt(12)) {
            HStack(spacing: m.pt(10)) {
                Image(systemName: "server.rack")
                    .font(.dm(13)).foregroundStyle(Color.dmRowText)
                    .frame(width: m.pt(30), height: m.pt(30))
                    .background(Color.dmActive, in: RoundedRectangle(cornerRadius: m.pt(9), style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name).font(.dm(14, weight: .semibold)).foregroundStyle(Color.dmInk)
                    if let address { Text(verbatim: address).font(.dm(11.5)).foregroundStyle(Color.dmMuted) }
                }
                Spacer()
                DMButton("Details", variant: .ghost, size: .small, action: details)
            }
            if let snapshot = state?.snapshot {
                HStack(spacing: m.pt(8)) {
                    kpi("Load 1m", snapshot.load.load1.formatted(.number.precision(.fractionLength(2))),
                        "5m \(snapshot.load.load5.formatted(.number.precision(.fractionLength(2))))")
                    kpi("RAM used", "\(snapshot.memory.usedBytes * 100 / max(snapshot.memory.totalBytes, 1))%",
                        "\(Self.gb(snapshot.memory.usedBytes)) of \(Self.gb(snapshot.memory.totalBytes))")
                    kpi("Disk free", Self.gb(snapshot.disk.availableBytes),
                        "of \(Self.gb(snapshot.disk.usedBytes + snapshot.disk.availableBytes))")
                }
                LoadSparkline(points: points.count < 3 ? [snapshot.load.load15, snapshot.load.load5, snapshot.load.load1] : points,
                              tint: snapshot.memory.usedBytes * 100 / max(snapshot.memory.totalBytes, 1) > 65 ? .dmWarning : .dmInfo)
                    .frame(height: m.pt(110))
                let users = snapshot.users.sorted { $0.rssBytes > $1.rssBytes }.prefix(6)
                if !users.isEmpty {
                    VStack(alignment: .leading, spacing: m.pt(6)) {
                        Text(verbatim: "RAM by user").font(.dm(13, weight: .semibold)).foregroundStyle(Color.dmInk)
                        let top = max(users.first?.rssBytes ?? 1, 1)
                        ForEach(Array(users), id: \.user) { user in
                            HStack(spacing: m.pt(10)) {
                                Text(verbatim: user.user).font(.dm(12)).foregroundStyle(Color.dmRowText)
                                    .frame(width: m.pt(120), alignment: .leading).lineLimit(1)
                                GeometryReader { proxy in
                                    Capsule().fill(Color.dmInfo)
                                        .frame(width: proxy.size.width * CGFloat(user.rssBytes) / CGFloat(top), height: m.pt(6))
                                        .frame(maxHeight: .infinity, alignment: .center)
                                }
                                Text(verbatim: Self.gb(user.rssBytes)).font(.dm(12)).foregroundStyle(Color.dmMuted)
                                    .frame(width: m.pt(64), alignment: .trailing)
                            }
                            .frame(height: m.pt(22))
                        }
                    }
                }
            } else if let error = state?.errorText {
                Text(verbatim: error).font(.dm(12.5)).foregroundStyle(Color.dmMuted)
            } else {
                DMSkeleton { DMSkeletonText(size: 20, width: .fixed(120)) }
            }
        }
        .padding(m.pt(14))
        .background(Color.dmSidebarBg.opacity(0.6), in: RoundedRectangle(cornerRadius: m.radius.panel, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: m.radius.panel, style: .continuous).strokeBorder(Color.dmDivider, lineWidth: 1))
    }

    private func kpi(_ label: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: m.pt(2)) {
            Text(verbatim: label.uppercased()).font(.dm(10.5, weight: .semibold)).kerning(0.5).foregroundStyle(Color.dmMuted)
            Text(verbatim: value).font(.dm(20, weight: .bold)).foregroundStyle(Color.dmInk)
            Text(verbatim: detail).font(.dm(11)).foregroundStyle(Color.dmMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, m.pt(12))
        .padding(.vertical, m.pt(10))
        .background(Color.dmContentBg, in: RoundedRectangle(cornerRadius: m.pt(10), style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: m.pt(10), style: .continuous).strokeBorder(Color.dmDivider, lineWidth: 1))
    }

    static func gb(_ bytes: Int64) -> String {
        let value = Double(bytes) / 1_073_741_824
        return value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0))) + " GB"
    }
}

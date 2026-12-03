import SwiftUI
import AppKit
import DevmachineCore

struct PullRequestsPage: View {
    enum Filter: String, CaseIterable {
        case open = "Open", review = "Needs review", drafts = "Drafts", failing = "Failing checks"
    }

    @EnvironmentObject private var store: PRStore
    @Environment(\.dmMetrics) private var m
    @State private var filter: Filter = .open
    @State private var selectedID: String?
    @State private var query = ""

    private var rows: [PullRequest] {
        let all = store.forest.map(\.pr)
        let filtered: [PullRequest]
        switch filter {
        case .open: filtered = all.filter { !$0.isDraft }
        case .review: filtered = all.filter { $0.reviewDecision == "REVIEW_REQUIRED" || $0.reviewDecision.isEmpty }
        case .drafts: filtered = all.filter(\.isDraft)
        case .failing: filtered = all.filter { $0.ci == .failure }
        }
        guard !query.isEmpty else { return filtered }
        return filtered.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.repo.localizedCaseInsensitiveContains(query) }
    }

    private var selected: PullRequest? {
        rows.first { $0.id == selectedID } ?? rows.first
    }

    var body: some View {
        HStack(spacing: 0) {
            list
                .frame(width: m.pt(460))
            Rectangle().fill(Color.dmDivider).frame(width: 1)
            Group {
                if let selected {
                    detail(selected).id(selected.id).transition(.opacity)
                } else {
                    DMStatusView(kind: .empty(systemImage: "checkmark.circle", text: "No pull requests here"))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color.dmContentBg)
        .onAppear { if !store.hasLoadedOnce { store.refresh() } }
        .animation(.easeOut(duration: 0.2), value: selected?.id)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: m.pt(8)) {
            HStack(spacing: m.pt(8)) {
                Text(verbatim: "Pull requests").font(.dm(20, weight: .bold)).foregroundStyle(Color.dmInk)
                Text(verbatim: "\(store.forest.count)").font(.dm(14)).foregroundStyle(Color.dmMuted)
                Spacer()
                DMSearchField(prompt: "Filter", text: $query)
                    .padding(.horizontal, m.space.md)
                    .frame(width: m.pt(160), height: m.pt(30))
                    .background(Color.dmSelection, in: RoundedRectangle(cornerRadius: m.radius.control, style: .continuous))
                DMIconButton(systemImage: "arrow.clockwise", tint: nil) { store.refresh() }
                    .dmHelp("Refresh")
            }
            DMTabStrip(tabs: Filter.allCases, selection: $filter, title: \.rawValue, fontSize: 12, grouped: true)
            ScrollView {
                LazyVStack(spacing: m.pt(2)) {
                    ForEach(rows) { pr in
                        row(pr)
                    }
                }
            }
        }
        .padding(m.pt(14))
    }

    private func row(_ pr: PullRequest) -> some View {
        let isOn = pr.id == selected?.id
        return HStack(spacing: m.pt(10)) {
            DMPRStateIcon(state: pr.isDraft ? .draft : .open, size: 14)
            VStack(alignment: .leading, spacing: m.pt(2)) {
                Text(verbatim: pr.title).font(.dm(13, weight: .medium)).foregroundStyle(Color.dmInk).lineLimit(1)
                Text(verbatim: "#\(pr.number) · \(pr.repo.split(separator: "/").last.map(String.init) ?? pr.repo)")
                    .font(.dm(11.5)).foregroundStyle(Color.dmMuted).lineLimit(1)
            }
            Spacer(minLength: 0)
            ciMark(pr.ci)
        }
        .padding(m.pt(10))
        .background(isOn ? Color.dmActive : Color.clear, in: RoundedRectangle(cornerRadius: m.pt(10), style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { selectedID = pr.id }
    }

    @ViewBuilder
    private func ciMark(_ ci: CIState) -> some View {
        switch ci {
        case .success: Image(systemName: "checkmark").font(.dm(11, weight: .bold)).foregroundStyle(Color.dmSuccess)
        case .failure: Image(systemName: "xmark").font(.dm(11, weight: .bold)).foregroundStyle(Color.dmDanger)
        case .pending: ProgressView().controlSize(.mini)
        case .none: EmptyView()
        }
    }

    private func detail(_ pr: PullRequest) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: m.pt(20)) {
                HStack(alignment: .top, spacing: m.pt(12)) {
                    DMPRStateIcon(state: pr.isDraft ? .draft : .open, size: 18).padding(.top, m.pt(4))
                    VStack(alignment: .leading, spacing: m.pt(6)) {
                        Text(verbatim: pr.title).font(.dm(20, weight: .bold)).foregroundStyle(Color.dmInk)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: m.pt(5)) {
                            Text(verbatim: "#\(pr.number) · \(pr.repo) · wants to merge")
                            Text(verbatim: pr.headRefName).font(.dm(12, design: .monospaced)).foregroundStyle(Color.dmRowText)
                                .padding(.horizontal, m.pt(6)).background(Color.dmActive, in: RoundedRectangle(cornerRadius: m.pt(5)))
                            Text(verbatim: "into")
                            Text(verbatim: pr.baseRefName).font(.dm(12, design: .monospaced)).foregroundStyle(Color.dmRowText)
                                .padding(.horizontal, m.pt(6)).background(Color.dmActive, in: RoundedRectangle(cornerRadius: m.pt(5)))
                        }
                        .font(.dm(12.5))
                        .foregroundStyle(Color.dmMuted)
                    }
                }
                HStack(spacing: m.pt(8)) {
                    DMPill(text: Self.ciText(pr.ci), color: Self.ciColor(pr.ci))
                    DMPill(text: Self.reviewText(pr), color: Color.dmMuted)
                }
                HStack(spacing: m.pt(8)) {
                    DMButton("Open on GitHub", systemImage: "arrow.up.right") {
                        if let url = URL(string: pr.url) { NSWorkspace.shared.open(url) }
                    }
                    DMButton("Copy link", systemImage: "link", variant: .outline) { Pasteboard.copy(pr.url) }
                }
            }
            .padding(m.pt(28))
        }
    }

    static func ciText(_ ci: CIState) -> String {
        switch ci {
        case .success: return "Checks passed"
        case .failure: return "Checks failed"
        case .pending: return "Checks running"
        case .none: return "No checks"
        }
    }

    static func ciColor(_ ci: CIState) -> Color {
        switch ci {
        case .success: return .dmSuccess
        case .failure: return .dmDanger
        case .pending: return .dmInfo
        case .none: return .dmMuted
        }
    }

    static func reviewText(_ pr: PullRequest) -> String {
        if pr.isDraft { return "Draft" }
        switch pr.reviewDecision {
        case "APPROVED": return "Approved"
        case "CHANGES_REQUESTED": return "Changes requested"
        default: return "Review requested"
        }
    }
}

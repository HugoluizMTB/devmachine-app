import SwiftUI
import AppKit
import DevmachineCore

struct GitTab: View {
    @Environment(\.dmMetrics) private var m
    @ObservedObject var store: GitStore
    let target: CommandTarget
    var workspace: String?
    @EnvironmentObject var model: AppModel

    @State private var committing = false
    @State private var message = ""

    var body: some View {
        Group {
            if let snapshot = store.snapshot {
                content(snapshot)
            } else {
                stateMessage
            }
        }
        .onAppear { store.start(target, workspace: workspace) }
        .onDisappear { store.stop() }
        .onChange(of: target.key) { _, _ in store.start(target, workspace: workspace) }
        .sheet(item: $store.removal) { request in
            WorktreeRemovalSheet(
                request: request,
                onRemove: { store.confirmRemoval(options: $0) },
                onRemoveAsAdmin: { store.confirmAdminRemoval(options: $0) },
                onPrune: { store.prune() },
                onDeleteLeftover: { store.deleteLeftover() },
                onCancel: { store.cancelRemoval() })
        }
        .sheet(item: $store.mergedRemoval) { request in
            MergedWorktreesRemovalSheet(
                request: request,
                onRemove: { store.confirmMergedRemoval(deleteBranches: $0) },
                onCancel: { store.cancelMergedRemoval() })
        }
    }

    private func content(_ snapshot: GitSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headCard(snapshot)
                if snapshot.worktrees.count > 1 || !snapshot.leftovers.isEmpty {
                    worktreesCard(snapshot)
                }
                historyCard(snapshot)
            }
            .padding(.top, m.pt(6))
        }
        .sheet(isPresented: $committing) { commitSheet(snapshot) }
        .alert("Git", isPresented: Binding(get: { store.syncFailure != nil }, set: { if !$0 { store.syncFailure = nil } })) {
            Button("OK") {}
        } message: {
            Text(verbatim: store.syncFailure ?? "")
        }
    }

    @ViewBuilder
    private var stateMessage: some View {
        VStack(spacing: 0) {
            Spacer()
            if store.isLoading {
                ProgressView().controlSize(.small)
            } else {
                Text(store.errorText ?? "Not a git repository")
                    .font(.dm(12))
                    .foregroundStyle(Color.dmMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, m.pt(14))
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: m.pt(8)) { content() }
            .padding(m.pt(12))
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(ContextCard())
    }

    private func cardTitle(_ title: String, count: Int? = nil) -> some View {
        HStack {
            Text(verbatim: title).font(.dm(13, weight: .semibold)).foregroundStyle(Color.dmInk)
            Spacer(minLength: 0)
            if let count { Text(verbatim: "\(count)").font(.dm(11.5)).foregroundStyle(Color.dmMuted.opacity(0.7)).monospacedDigit() }
        }
    }

    private func pill(_ text: String, _ tint: Color) -> some View {
        Text(verbatim: text)
            .font(.dm(11.5, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, m.pt(8))
            .frame(height: m.pt(22))
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: m.pt(7), style: .continuous))
    }

    private func headCard(_ snapshot: GitSnapshot) -> some View {
        card {
            HStack(spacing: m.pt(8)) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.dm(11, weight: .semibold))
                    .foregroundStyle(Color.dmSpecial)
                    .frame(width: m.pt(24), height: m.pt(24))
                    .background(Color.dmSpecial.opacity(0.14), in: RoundedRectangle(cornerRadius: m.pt(7), style: .continuous))
                Text(headName(snapshot))
                    .font(.dm(13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.dmInk)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                DMIconButton(systemImage: "arrow.clockwise", size: 11, tint: nil) { store.refresh() }
                    .help("Refresh")
            }
            HStack(spacing: m.pt(6)) {
                Text(verbatim: snapshot.upstream ?? "no upstream")
                    .font(.dm(11.5, design: .monospaced))
                    .foregroundStyle(Color.dmMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                if snapshot.upstream != nil, snapshot.ahead == 0, snapshot.behind == 0 {
                    pill("Up to date", Color.dmCalm(.success))
                }
                if snapshot.ahead > 0 { pill("↑\(snapshot.ahead)", Color.dmCalm(.info)) }
                if snapshot.behind > 0 { pill("↓\(snapshot.behind)", Color.dmCalm(.info)) }
                if snapshot.isDirty { pill(changesLabel(snapshot.dirtyFiles), Color.dmCalm(.caution)) }
            }
            HStack(spacing: m.pt(4)) {
                DMButton("Commit…", variant: .outline, size: .small) { message = ""; committing = true }
                    .disabled(!snapshot.isDirty || store.syncing != nil)
                DMButton("Pull", variant: .ghost, size: .small) { store.pull() }
                    .disabled(snapshot.upstream == nil || store.syncing != nil)
                DMButton("Push", variant: .ghost, size: .small) { store.push() }
                    .disabled(snapshot.ahead == 0 && snapshot.upstream != nil || store.syncing != nil)
                if let syncing = store.syncing {
                    ProgressView().controlSize(.small)
                    Text(verbatim: syncing + "…").font(.dm(11.5)).foregroundStyle(Color.dmMuted)
                }
            }
            .padding(.top, m.pt(2))
        }
    }

    private func commitSheet(_ snapshot: GitSnapshot) -> some View {
        VStack(alignment: .leading, spacing: m.pt(12)) {
            Text(verbatim: "Commit \(changesLabel(snapshot.dirtyFiles)) on \(headName(snapshot))")
                .font(.dm(15, weight: .semibold)).foregroundStyle(Color.dmInk)
            Text(verbatim: "Every change in the worktree goes in, new files included.")
                .font(.dm(12)).foregroundStyle(Color.dmMuted)
            TextField("Message", text: $message, axis: .vertical)
                .lineLimit(3...6)
                .dmField()
                .font(.dm(13))
            HStack {
                Spacer()
                DMButton("Cancel", variant: .ghost) { committing = false }
                    .keyboardShortcut(.cancelAction)
                DMButton("Commit") {
                    store.commit(message: message)
                    committing = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(m.pt(20))
        .frame(width: m.pt(420))
    }

    private func worktreesCard(_ snapshot: GitSnapshot) -> some View {
        card {
            HStack {
                Text(verbatim: "Worktrees").font(.dm(13, weight: .semibold)).foregroundStyle(Color.dmInk)
                Spacer(minLength: 0)
                if !store.mergedWorktrees.isEmpty {
                    DMButton(WorktreeRemovalText.removeMergedTitle(store.mergedWorktrees.count), variant: .ghost, size: .small) {
                        store.requestMergedRemoval()
                    }
                    .help("Remove the worktrees that are clean and fully merged into the main branch")
                }
                Text(verbatim: "\(snapshot.worktrees.count)").font(.dm(11.5)).foregroundStyle(Color.dmMuted.opacity(0.7))
            }
            VStack(spacing: m.pt(4)) {
                ForEach(snapshot.worktrees, id: \.path) { worktree in
                    WorktreeRow(
                        worktree: worktree,
                        isCurrent: worktree.path == snapshot.root,
                        block: WorktreeRemoval.block(worktree, currentRoot: snapshot.root),
                        onRemove: { store.requestRemoval(worktree) })
                }
                ForEach(snapshot.leftovers, id: \.self) { path in
                    LeftoverRow(path: path, onRemove: { store.requestLeftoverRemoval(path) })
                }
            }
        }
    }

    private func historyCard(_ snapshot: GitSnapshot) -> some View {
        card {
            cardTitle("History")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(snapshot.commits.enumerated()), id: \.offset) { index, commit in
                    CommitRow(commit: commit, index: index, isLast: index == snapshot.commits.count - 1, copy: copy)
                }
            }
        }
    }

    private func copy(_ text: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        model.flashToast(label)
    }

    private func headName(_ snapshot: GitSnapshot) -> String {
        if let branch = snapshot.branch { return branch }
        if let detached = snapshot.detachedHead { return "detached at \(detached.prefix(7))" }
        return "no branch"
    }

    private func changesLabel(_ count: Int) -> String {
        count == 1 ? "1 change" : "\(count) changes"
    }
}

/// What the small dot in front of a worktree means.
enum WorktreeDot {
    static let currentHelp = "This session is in this worktree"
    static let otherHelp = "Another worktree of this repository"
    static let prunableHelp = "Its folder is gone; git still remembers it"
    static let leftoverHelp = "A folder left behind after git stopped listing this worktree"
}

private struct WorktreeRow: View {
    @Environment(\.dmMetrics) private var m
    let worktree: GitSnapshot.Worktree
    let isCurrent: Bool
    let block: WorktreeRemoval.Block?
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: m.pt(9)) {
            Image(systemName: "macwindow")
                .font(.dm(13))
                .foregroundStyle(Color.dmMuted)
                .frame(width: m.pt(16))
            VStack(alignment: .leading, spacing: m.pt(1)) {
                Text(verbatim: (worktree.path as NSString).lastPathComponent)
                    .font(.dm(12.5, weight: .medium))
                    .foregroundStyle(isCurrent ? Color.dmInk : Color.dmRowText)
                    .lineLimit(1)
                Text(verbatim: [worktree.branch, isCurrent ? WorktreeDot.currentHelp : worktree.isPrunable ? WorktreeDot.prunableHelp : WorktreeDot.otherHelp]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.dm(11))
                    .foregroundStyle(Color.dmMuted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            if worktree.isLocked {
                Image(systemName: "lock")
                    .font(.dm(11))
                    .foregroundStyle(Color.dmMuted.opacity(0.7))
                    .help("Locked" + (worktree.lockReason.map { ": \($0)" } ?? ""))
            }
            if !isCurrent {
                DMButton("Remove…", variant: .ghostDanger, size: .small, action: onRemove)
                    .disabled(block != nil)
                    .help(block?.reason ?? "Remove Worktree…")
            }
        }
        .padding(m.pt(8))
        .background(isCurrent ? Color.dmActive : hovering ? Color.dmHover : Color.clear,
                    in: RoundedRectangle(cornerRadius: m.pt(9), style: .continuous))
        .overlay {
            if isCurrent {
                RoundedRectangle(cornerRadius: m.pt(9), style: .continuous).strokeBorder(Color.dmDivider, lineWidth: 1)
            }
        }
        .padding(.horizontal, -m.pt(6))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Remove Worktree…", action: onRemove).disabled(block != nil)
            if let block { Text(verbatim: block.reason) }
        }
        .help(worktree.path)
    }
}

private struct LeftoverRow: View {
    @Environment(\.dmMetrics) private var m
    let path: String
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: m.pt(9)) {
            Image(systemName: "folder.badge.questionmark")
                .font(.dm(13))
                .foregroundStyle(Color.dmCalm(.caution))
                .frame(width: m.pt(16))
            VStack(alignment: .leading, spacing: m.pt(1)) {
                Text(verbatim: (path as NSString).lastPathComponent)
                    .font(.dm(12.5, weight: .medium)).foregroundStyle(Color.dmRowText).lineLimit(1)
                Text(verbatim: WorktreeDot.leftoverHelp).font(.dm(11)).foregroundStyle(Color.dmMuted).lineLimit(2)
            }
            Spacer(minLength: 0)
            DMButton("Remove…", variant: .ghostDanger, size: .small, action: onRemove)
        }
        .padding(m.pt(8))
        .padding(.horizontal, -m.pt(6))
        .contextMenu { Button("Remove Leftover Folder…", action: onRemove) }
        .help(path)
    }
}

private struct CommitRow: View {
    @Environment(\.dmMetrics) private var m
    let commit: GitSnapshot.Commit
    let index: Int
    let isLast: Bool
    let copy: (String, String) -> Void
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: m.pt(10)) {
            ZStack(alignment: .top) {
                Rectangle()
                    .fill(Color.dmStroke)
                    .frame(width: 1)
                    .padding(.top, index == 0 ? m.pt(8) : 0)
                    .frame(maxHeight: isLast ? m.pt(8) : .infinity, alignment: .top)
                dot.padding(.top, m.pt(4))
            }
            .frame(width: m.pt(9))
            VStack(alignment: .leading, spacing: m.pt(2)) {
                Text(commit.subject)
                    .font(.dm(12.5, weight: .medium))
                    .foregroundStyle(Color.dmRowText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: m.pt(6)) {
                    Text(commit.sha).font(.dm(10.5, design: .monospaced)).foregroundStyle(Color.dmMuted.opacity(0.7))
                    Text(verbatim: "\(commit.author) · \(commit.age)").font(.dm(11)).foregroundStyle(Color.dmMuted)
                    if index == 0 {
                        Text(verbatim: "HEAD").font(.dm(10.5, weight: .bold)).foregroundStyle(Color.dmSpecial)
                    }
                }
            }
            .padding(.vertical, m.pt(5))
            Spacer(minLength: 0)
            if hovering {
                DMIconButton(systemImage: "doc.on.doc", size: 11, tint: nil) { copy(commit.sha, "Copied SHA") }
                    .help("Copy SHA")
                    .padding(.top, m.pt(3))
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Copy SHA") { copy(commit.sha, "Copied SHA") }
            Button("Copy subject") { copy(commit.subject, "Copied subject") }
        }
        .help(commit.refs.isEmpty ? commit.subject : commit.subject + "\n" + commit.refs.joined(separator: ", "))
    }

    @ViewBuilder
    private var dot: some View {
        if index == 0 {
            Circle().fill(Color.dmSpecial)
                .frame(width: m.pt(9), height: m.pt(9))
                .background(Circle().fill(Color.dmSpecial.opacity(0.18)).padding(-m.pt(3)))
        } else {
            Circle().fill(Color.dmContentBg)
                .frame(width: m.pt(9), height: m.pt(9))
                .overlay(Circle().strokeBorder(Color.dmMuted.opacity(0.7), lineWidth: 2))
        }
    }
}

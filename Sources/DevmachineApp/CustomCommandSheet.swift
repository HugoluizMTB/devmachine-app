import SwiftUI
import DevmachineCore

/// Asks for the raw command a new session runs, with the workspace's recent
/// commands one click away.
struct CustomCommandSheet: View {
    @Environment(\.dmMetrics) private var m
    let workspaceName: String
    let recents: [String]
    let onRun: (String) -> Void
    var onRemove: (String) -> Void = { _ in }
    let onCancel: () -> Void
    @State private var command = ""
    @FocusState private var fieldFocused: Bool

    private var canRun: Bool { CustomSessionCommand.normalized(command) != nil }

    var body: some View {
        DMDialog(
            title: "Custom command",
            subtitle: "A line typed into a new session in \(workspaceName), saved for next time.",
            systemImage: "terminal", width: 520, onClose: onCancel,
            content: {
                DMDialogField(label: "Command", hint: "It runs in the new session's shell, in the folder you start it from.") {
                    TextField("claude --model opus", text: $command, axis: .vertical)
                        .lineLimit(2...4)
                        .font(.dm(13, design: .monospaced))
                        .dmField()
                        .focused($fieldFocused)
                        .onSubmit { if canRun { onRun(command) } }
                }
                if !recents.isEmpty {
                    VStack(alignment: .leading, spacing: m.pt(6)) {
                        Text(verbatim: "SAVED COMMANDS")
                            .font(.dm(11, weight: .semibold)).kerning(0.5)
                            .foregroundStyle(Color.dmMuted.opacity(0.7))
                        VStack(spacing: 0) {
                            ForEach(recents, id: \.self) { recent in
                                SavedCommandRow(command: recent, run: { onRun(recent) }, remove: { onRemove(recent) })
                            }
                        }
                        .background(Color.dmBand, in: RoundedRectangle(cornerRadius: m.pt(10), style: .continuous))
                    }
                }
            },
            trailing: {
                DMButton("Cancel", variant: .ghost, action: onCancel)
                DMButton("Start session") { onRun(command) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canRun)
            })
        .onAppear { fieldFocused = true }
    }
}

private struct SavedCommandRow: View {
    let command: String
    let run: () -> Void
    let remove: () -> Void
    @Environment(\.dmMetrics) private var m
    @State private var hovering = false

    var body: some View {
        HStack(spacing: m.pt(10)) {
            Image(systemName: "terminal")
                .font(.dm(11))
                .foregroundStyle(Color.dmMuted)
                .frame(width: m.pt(24), height: m.pt(24))
                .background(Color.dmActive, in: RoundedRectangle(cornerRadius: m.pt(7), style: .continuous))
            Text(verbatim: command)
                .font(.dm(12, design: .monospaced))
                .foregroundStyle(Color.dmRowText)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            DMIconButton(systemImage: "xmark", size: 9, tint: nil, action: remove)
                .help("Remove from saved commands")
                .opacity(hovering ? 1 : 0)
        }
        .padding(.horizontal, m.pt(10))
        .frame(height: m.pt(40))
        .background(hovering ? Color.dmHover : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: run)
        .help(command)
    }
}

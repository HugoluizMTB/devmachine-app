import SwiftUI

enum DMDialogTone {
    case accent, warning, danger

    var color: Color {
        switch self {
        case .accent: return .dmAccent
        case .warning: return .dmWarning
        case .danger: return .dmDanger
        }
    }
}

struct DMDialogGlyph: View {
    let systemImage: String
    var tone: DMDialogTone = .accent
    var size: CGFloat = 34
    @Environment(\.dmMetrics) private var m

    var body: some View {
        Image(systemName: systemImage)
            .font(.dm(size * 0.48, weight: .medium))
            .foregroundStyle(tone.color)
            .frame(width: m.pt(size), height: m.pt(size))
            .background(tone.color.opacity(0.12), in: RoundedRectangle(cornerRadius: m.pt(size * 0.3), style: .continuous))
    }
}

struct DMDialog<Content: View, Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String?
    var systemImage: String?
    var tone: DMDialogTone = .accent
    var width: CGFloat = 560
    var onClose: (() -> Void)?
    @ViewBuilder let content: () -> Content
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.dmMetrics) private var m

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: m.pt(12)) {
                if let systemImage {
                    DMDialogGlyph(systemImage: systemImage, tone: tone)
                }
                VStack(alignment: .leading, spacing: m.pt(3)) {
                    Text(verbatim: title)
                        .font(.dm(17, weight: .bold))
                        .foregroundStyle(Color.dmInk)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(verbatim: subtitle)
                            .font(.dm(12.5))
                            .foregroundStyle(Color.dmMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if let onClose {
                    DMIconButton(systemImage: "xmark", size: 11, tint: nil, action: onClose)
                        .keyboardShortcut(.cancelAction)
                        .help("Close")
                }
            }
            .padding(.leading, m.pt(20))
            .padding(.trailing, m.pt(18))
            .padding(.top, m.pt(18))
            .padding(.bottom, m.pt(12))
            VStack(alignment: .leading, spacing: m.pt(14), content: content)
                .padding(.horizontal, m.pt(20))
                .padding(.top, m.pt(4))
                .padding(.bottom, m.pt(16))
            HStack(spacing: m.pt(8)) {
                leading()
                Spacer(minLength: m.pt(8))
                trailing()
            }
            .padding(.leading, m.pt(20))
            .padding(.trailing, m.pt(16))
            .padding(.vertical, m.pt(12))
            .background(Color.dmInk.opacity(0.02))
            .overlay(alignment: .top) { Rectangle().fill(Color.dmDivider).frame(height: 1) }
        }
        .frame(width: m.pt(width))
        .background(Color.dmRaised)
    }
}

extension DMDialog where Leading == EmptyView {
    init(
        title: String, subtitle: String? = nil, systemImage: String? = nil, tone: DMDialogTone = .accent,
        width: CGFloat = 560, onClose: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content, @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.init(
            title: title, subtitle: subtitle, systemImage: systemImage, tone: tone, width: width, onClose: onClose,
            content: content, leading: { EmptyView() }, trailing: trailing)
    }
}

struct DMConfirmDialog<Extra: View, Buttons: View>: View {
    let systemImage: String
    var tone: DMDialogTone = .danger
    let title: String
    let message: String
    @ViewBuilder let extra: () -> Extra
    @ViewBuilder let buttons: () -> Buttons
    @Environment(\.dmMetrics) private var m

    var body: some View {
        VStack(spacing: m.pt(10)) {
            DMDialogGlyph(systemImage: systemImage, tone: tone, size: 44)
                .padding(.bottom, m.pt(4))
            Text(verbatim: title)
                .font(.dm(17, weight: .bold))
                .foregroundStyle(Color.dmInk)
                .multilineTextAlignment(.center)
            Text(verbatim: message)
                .font(.dm(13))
                .foregroundStyle(Color.dmMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            extra()
            HStack(spacing: m.pt(8)) { buttons() }
                .padding(.top, m.pt(8))
        }
        .padding(m.pt(24))
        .frame(width: m.pt(400))
        .background(Color.dmRaised)
    }
}

struct DMDialogField<Content: View>: View {
    let label: String
    var hint: String?
    @ViewBuilder let content: () -> Content
    @Environment(\.dmMetrics) private var m

    var body: some View {
        VStack(alignment: .leading, spacing: m.pt(6)) {
            Text(verbatim: label)
                .font(.dm(12, weight: .semibold))
                .foregroundStyle(Color.dmRowText)
            content()
            if let hint {
                Text(verbatim: hint)
                    .font(.dm(11.5))
                    .foregroundStyle(Color.dmMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

import SwiftUI

struct ContextCardTitle: View {
    let title: String
    @Environment(\.dmMetrics) private var m

    private var look: (String, Color) {
        switch title.uppercased() {
        case "ASK": return ("bubble.left.and.text.bubble.right", .dmInfo)
        case "SHORTCUTS": return ("bolt.fill", .dmCaution)
        case "PULL REQUESTS": return ("arrow.triangle.pull", .dmSuccess)
        case "LINKS": return ("link", .dmSpecial)
        case "MONITORS", "ACTIVITY": return ("waveform.path.ecg", .dmInfo)
        case "SHELLS": return ("terminal", .dmMuted)
        case "SUB-AGENTS": return ("person.2", .dmSpecial)
        case "TO-DO": return ("checklist", .dmSuccess)
        default: return ("square.grid.2x2", .dmMuted)
        }
    }

    var body: some View {
        HStack(spacing: m.pt(8)) {
            Image(systemName: look.0)
                .font(.dm(11, weight: .semibold))
                .foregroundStyle(look.1)
                .frame(width: m.pt(24), height: m.pt(24))
                .background(look.1.opacity(0.14), in: RoundedRectangle(cornerRadius: m.pt(7), style: .continuous))
            Text(verbatim: title.capitalized(with: nil).replacingOccurrences(of: "To-Do", with: "To-do"))
                .font(.dm(12.5, weight: .semibold))
                .foregroundStyle(Color.dmInk)
        }
    }
}

struct ContextCard: ViewModifier {
    @Environment(\.dmMetrics) private var m

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: m.pt(12), style: .continuous)
        content
            .background(Color.dmContentBg, in: shape)
            .overlay(shape.strokeBorder(Color.dmDivider, lineWidth: 1).allowsHitTesting(false))
            .padding(.horizontal, m.pt(8))
            .padding(.vertical, m.pt(4))
    }
}

struct ActivityCounters: View {
    struct Counter: Identifiable {
        let id: String
        let title: String
        let count: Int
    }

    let counters: [Counter]
    @Binding var expanded: String?
    @Environment(\.dmMetrics) private var m

    var body: some View {
        HStack(spacing: 0) {
            ForEach(counters) { counter in
                VStack(spacing: m.pt(2)) {
                    Text(verbatim: "\(counter.count)")
                        .font(.dm(17, weight: .semibold))
                        .foregroundStyle(counter.count > 0 ? Color.dmInk : Color.dmMuted)
                    Text(verbatim: counter.title)
                        .font(.dm(11))
                        .foregroundStyle(Color.dmMuted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, m.pt(10))
                .background(
                    RoundedRectangle(cornerRadius: m.pt(9), style: .continuous)
                        .fill(expanded == counter.id ? Color.dmActive : Color.clear))
                .contentShape(Rectangle())
                .onTapGesture {
                    guard counter.count > 0 else { return }
                    withAnimation(.easeOut(duration: 0.2)) { expanded = expanded == counter.id ? nil : counter.id }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
        .padding(m.pt(6))
    }
}

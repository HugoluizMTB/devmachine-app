import SwiftUI
import DevmachineCore

enum SessionRowState: Equatable {
    case idle, running, asking, ended

    var label: String? {
        switch self {
        case .idle: return nil
        case .running: return "Running"
        case .asking: return "Needs you"
        case .ended: return "Done"
        }
    }

    var tint: Color? {
        switch self {
        case .idle: return nil
        case .running: return .dmInfo
        case .asking: return .dmCaution
        case .ended: return .dmSuccess
        }
    }

    static func resolve(_ indicators: SessionIndicators?, settings: AppSettings, ended: Bool) -> SessionRowState {
        if let indicators {
            if settings.showsAttention && indicators.attention { return .asking }
            if settings.showsBusySpinner && indicators.busy { return .running }
        }
        return ended ? .ended : .idle
    }
}

@MainActor
@Observable
final class SessionTurnTracker {
    static let shared = SessionTurnTracker()

    private var busy: [String: Bool] = [:]
    private(set) var ended: Set<String> = []

    func observe(_ key: String, busy now: Bool, selected: Bool) {
        let was = busy[key] ?? false
        busy[key] = now
        if now {
            ended.remove(key)
        } else if was && !selected {
            ended.insert(key)
        }
    }

    func markSeen(_ key: String) {
        ended.remove(key)
    }
}

struct SessionRowStateStyle: ViewModifier {
    let state: SessionRowState
    @Environment(\.dmMetrics) private var m
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    func body(content: Content) -> some View {
        content
            .background {
                if let tint = state.tint {
                    shape
                        .fill(tint.opacity(0.08))
                        .overlay {
                            if state == .running && !reduceMotion {
                                sweep(tint)
                            }
                        }
                        .clipShape(shape)
                        .padding(.horizontal, m.pt(DMRowInset.outer))
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if let tint = state.tint {
                    shape
                        .strokeBorder(tint.opacity(state == .asking && pulse ? 0.6 : 0.3), lineWidth: 1)
                        .padding(.horizontal, m.pt(DMRowInset.outer))
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.5), value: state)
            .onAppear { startPulse() }
            .onChange(of: state) { _, _ in startPulse() }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: m.radius.row, style: .continuous)
    }

    private func sweep(_ tint: Color) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            GeometryReader { proxy in
                let period = 2.2
                let phase = context.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: period) / period
                let width = proxy.size.width
                LinearGradient(
                    colors: [tint.opacity(0), tint.opacity(0.14), tint.opacity(0)],
                    startPoint: .leading, endPoint: .trailing)
                    .frame(width: width * 0.45)
                    .offset(x: -width * 0.45 + phase * width * 1.45)
            }
        }
    }

    private func startPulse() {
        guard state == .asking, !reduceMotion else {
            pulse = false
            return
        }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            pulse = true
        }
    }
}

extension View {
    func sessionRowState(_ state: SessionRowState) -> some View {
        modifier(SessionRowStateStyle(state: state))
    }
}

struct StateCardStyle: ViewModifier {
    let state: SessionRowState
    @Environment(\.dmMetrics) private var m
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: m.radius.panel, style: .continuous)
        content
            .background {
                if let tint = state.tint {
                    shape.fill(LinearGradient(
                        colors: [tint.opacity(0.14), tint.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay {
                shape.strokeBorder(
                    state.tint.map { $0.opacity(state == .asking && pulse ? 0.75 : 0.4) } ?? Color.dmDivider,
                    lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .onAppear {
                guard state == .asking, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
            }
    }
}

extension View {
    func stateCard(_ state: SessionRowState) -> some View {
        modifier(StateCardStyle(state: state))
    }
}

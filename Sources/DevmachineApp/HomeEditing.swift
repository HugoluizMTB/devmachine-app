import SwiftUI
import DevmachineCore

enum HomeSection: String, CaseIterable, Identifiable {
    case machines, agents, sessions, clock, summary, next, prompt, apps

    var id: String { rawValue }

    var title: String {
        switch self {
        case .machines: return "Machines"
        case .agents: return "Coding agents"
        case .sessions: return "Sessions"
        case .clock: return "Clock"
        case .summary: return "Summary"
        case .next: return "Next scheduled"
        case .prompt: return "Quick prompt"
        case .apps: return "Published apps"
        }
    }

    var systemImage: String {
        switch self {
        case .machines: return "server.rack"
        case .agents: return "gauge.with.dots.needle.50percent"
        case .sessions: return "rectangle.stack"
        case .clock: return "clock"
        case .summary: return "checklist"
        case .next: return "calendar"
        case .prompt: return "text.cursor"
        case .apps: return "globe"
        }
    }
}

@MainActor
final class HomeLayout: ObservableObject {
    static let shared = HomeLayout()
    private static let key = "home.hiddenSections"

    @Published private(set) var hidden: Set<HomeSection>
    @Published var editing = false

    private init() {
        let raw = UserDefaults.standard.stringArray(forKey: Self.key) ?? []
        hidden = Set(raw.compactMap(HomeSection.init(rawValue:)))
    }

    func shows(_ section: HomeSection) -> Bool { !hidden.contains(section) }

    func remove(_ section: HomeSection) { update { $0.insert(section) } }

    func add(_ section: HomeSection) { update { $0.remove(section) } }

    private func update(_ change: (inout Set<HomeSection>) -> Void) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) { change(&hidden) }
        UserDefaults.standard.set(hidden.map(\.rawValue).sorted(), forKey: Self.key)
        if hidden.count == HomeSection.allCases.count { editing = true }
    }
}

private struct HomeEditable: ViewModifier {
    let section: HomeSection
    @ObservedObject private var layout = HomeLayout.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dmMetrics) private var m
    @State private var tilted = false

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(!layout.editing)
            .overlay {
                if layout.editing {
                    RoundedRectangle(cornerRadius: m.radius.panel + m.pt(3), style: .continuous)
                        .strokeBorder(Color.dmAccent.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .padding(-m.pt(3))
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if layout.editing {
                    UnevenRoundedRectangle(bottomTrailingRadius: m.pt(3), style: .continuous)
                        .trim(from: 0.25, to: 0.75)
                        .stroke(Color.dmAccent, lineWidth: 2)
                        .frame(width: m.pt(10), height: m.pt(10))
                        .padding(m.pt(4))
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                if layout.editing {
                    Button { layout.remove(section) } label: {
                        Image(systemName: "xmark")
                            .font(.dm(9, weight: .bold))
                            .foregroundStyle(Color.dmInk)
                            .frame(width: m.pt(20), height: m.pt(20))
                            .background(Color.dmRaised, in: Circle())
                            .overlay(Circle().strokeBorder(Color.dmStroke, lineWidth: 1))
                            .shadow(color: Color.dmShade.opacity(0.8), radius: 3, y: 2)
                    }
                    .buttonStyle(.plain)
                    .offset(x: -m.pt(9), y: -m.pt(9))
                    .accessibilityLabel("Remove \(section.title)")
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .rotationEffect(.degrees(layout.editing && !reduceMotion ? (tilted ? 0.25 : -0.25) : 0))
            .onChange(of: layout.editing, initial: true) { _, editing in
                guard editing, !reduceMotion else { tilted = false; return }
                withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { tilted = true }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }
}

extension View {
    func homeEditable(_ section: HomeSection) -> some View { modifier(HomeEditable(section: section)) }
}

struct HomeBottomBar: View {
    @ObservedObject var controller: HomeBoardController
    @ObservedObject private var layout = HomeLayout.shared
    @Environment(\.dmMetrics) private var m
    @State private var naming = false
    @State private var typed = ""
    @State private var showsWidgets = false

    var body: some View {
        HStack(spacing: m.pt(4)) {
            ForEach(controller.pages) { page in
                let on = page == controller.current
                Capsule()
                    .fill(on ? Color.dmInk : Color.dmStroke)
                    .frame(width: m.pt(on ? 20 : 7), height: m.pt(7))
                    .padding(.trailing, m.pt(4))
                    .contentShape(Rectangle().inset(by: -m.pt(6)))
                    .onTapGesture { withAnimation(HomePageDots.animation) { controller.show(page) } }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(page.title)
            }
            Text(verbatim: controller.current.title.lowercased())
                .font(.dm(12, weight: .semibold))
                .foregroundStyle(Color.dmRowText)
                .padding(.leading, m.pt(2))
                .padding(.trailing, m.pt(6))
            DMIconButton(systemImage: "plus", tint: nil) { typed = ""; naming = true }
                .dmHelp("New Home")
            DMIconButton(systemImage: "square.grid.2x2", tint: nil) { showsWidgets = true }
                .dmHelp("Add a widget")
                .popover(isPresented: $showsWidgets, arrowEdge: .top) { widgetList }
            DMButton(layout.editing ? "Done" : "Edit", variant: layout.editing ? .primary : .ghost, size: .small) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) { layout.editing.toggle() }
            }
        }
        .padding(.leading, m.pt(12))
        .padding(.trailing, m.pt(6))
        .padding(.vertical, m.pt(5))
        .liquidGlass(radius: m.pt(18), interactive: true)
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: controller.current)
        .alert("New Home", isPresented: $naming) {
            TextField("Name", text: $typed)
            Button("Create") { if controller.addPage(named: typed) { layout.editing = false } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: "Lower-case letters, digits and dashes. It is also the file's name.")
        }
    }

    private var widgetList: some View {
        let hidden = HomeSection.allCases.filter { !layout.shows($0) }
        return VStack(alignment: .leading, spacing: m.pt(2)) {
            Text(verbatim: "Add a widget").font(.dm(13, weight: .semibold)).foregroundStyle(Color.dmInk)
                .padding(.horizontal, m.pt(8)).padding(.bottom, m.pt(4))
            if hidden.isEmpty {
                Text(verbatim: "Every widget is on Home. Remove one in Edit to add it back here.")
                    .font(.dm(12)).foregroundStyle(Color.dmMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, m.pt(8))
            }
            ForEach(hidden) { section in
                Button {
                    layout.add(section)
                    if layout.hidden.isEmpty { showsWidgets = false }
                } label: {
                    HStack(spacing: m.pt(10)) {
                        Image(systemName: section.systemImage)
                            .font(.dm(12)).foregroundStyle(Color.dmRowText)
                            .frame(width: m.pt(26), height: m.pt(26))
                            .background(Color.dmActive, in: RoundedRectangle(cornerRadius: m.pt(8), style: .continuous))
                        Text(verbatim: section.title).font(.dm(12.5, weight: .medium)).foregroundStyle(Color.dmRowText)
                        Spacer(minLength: 0)
                        Image(systemName: "plus").font(.dm(11, weight: .semibold)).foregroundStyle(Color.dmMuted)
                    }
                    .padding(.horizontal, m.pt(8))
                    .frame(height: m.pt(36))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(m.pt(10))
        .frame(width: m.pt(260))
    }
}

struct HomeRoot: View {
    @ObservedObject private var controller = HomeBoardController.shared
    @Environment(\.dmMetrics) private var m

    var body: some View {
        ZStack(alignment: .bottom) {
            if controller.current.isFirst {
                HomeDashboard()
                    .transition(.move(edge: .leading))
                HomeBottomBar(controller: controller)
                    .padding(.bottom, m.pt(16))
            } else {
                HomeView()
                    .transition(.move(edge: .trailing))
            }
        }
        .clipped()
        .onAppear { controller.start() }
    }
}

private struct LiquidGlass: ViewModifier {
    let radius: CGFloat
    let tint: Color?
    let interactive: Bool

    private var rim: Color { ThemeRuntime.shared.isLight ? Color.dmContentBg : Color.dmInk }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if #available(macOS 26.0, *) {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .background(Color.dmInk.opacity(0.05), in: shape)
                    .glassEffect(.clear.tint(tint).interactive(interactive), in: shape)
            } else {
                content.dmGlass(in: shape)
            }
        }
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: rim.opacity(0.55), location: 0),
                        .init(color: rim.opacity(0.10), location: 0.35),
                        .init(color: rim.opacity(0.06), location: 0.65),
                        .init(color: rim.opacity(0.30), location: 1)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1.2)
            .allowsHitTesting(false))
        .shadow(color: Color.dmShade.opacity(0.25), radius: 18, y: 8)
    }
}

extension View {
    func liquidGlass(radius: CGFloat, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(radius: radius, tint: tint, interactive: interactive))
    }
}

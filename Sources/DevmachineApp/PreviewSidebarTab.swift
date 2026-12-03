import SwiftUI
import AppKit
import WebKit
import DevmachineCore

/// The context panel's Preview tab: what the selected session's workspace
/// can show in a browser, and a field for anything else.
struct PreviewSidebarTab: View {
    @Environment(\.dmMetrics) private var m
    let place: PreviewPlace
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var stats: StatsStore
    @ObservedObject private var targets = PreviewTargetsStore.shared
    @ObservedObject private var previews = PreviewStore.shared
    @ObservedObject private var tunnels = TunnelManager.shared
    @State private var address = ""
    @State private var hoveredPort: PreviewTarget.Kind?
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            field
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    listBody
                    tunnelsSection
                    hint
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            load(force: false)
            takePendingFocus()
        }
        .onChange(of: place) { _, _ in load(force: false) }
        .onChange(of: model.pendingPreviewField) { _, _ in takePendingFocus() }
    }

    private var parsed: PreviewInput? { PreviewInput.parse(address) }

    private var placeName: String {
        switch place {
        case .thisMac: return "this Mac"
        case let .workspace(name): return name
        }
    }

    private var header: some View {
        HStack(spacing: m.pt(4)) {
            (Text(verbatim: "Previews for ").foregroundColor(Color.dmMuted)
                + Text(verbatim: placeName).foregroundColor(Color.dmInk).fontWeight(.semibold))
                .font(.dm(12))
                .lineLimit(1)
            Spacer(minLength: 0)
            DMIconButton(systemImage: "arrow.clockwise", size: 12, tint: nil) { load(force: true) }
                .help("Look again")
        }
        .padding(.leading, m.pt(18))
        .padding(.trailing, m.pt(12))
        .padding(.top, m.pt(8))
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: m.pt(5)) {
            HStack(spacing: m.space.sm) {
                TextField("Port or URL", text: $address)
                    .dmField()
                    .font(.dm(12, design: .monospaced))
                    .focused($fieldFocused)
                    .onSubmit { openTyped() }
                DMButton("Open", variant: .outline, size: .small) { openTyped() }
                    .disabled(parsed == nil)
            }
            if !address.isEmpty, parsed == nil {
                Text(verbatim: "Type a port like 3000, or an http(s) address.")
                    .font(.dm(10.5))
                    .foregroundStyle(Color.dmMuted)
            }
        }
        .padding(.horizontal, m.pt(14))
        .padding(.top, m.pt(6))
        .padding(.bottom, m.space.xs)
    }

    @ViewBuilder
    private var listBody: some View {
        switch targets.phase(for: place) {
        case .loading, nil:
            DMStatusView(kind: .loading("Looking for sites and dev servers…"))
                .frame(minHeight: m.pt(160))
        case let .failed(message):
            DMStatusView(kind: .failed(
                title: "Couldn't list what to preview", message: message, retry: { load(force: true) }))
                .frame(minHeight: m.pt(200))
        case let .loaded(list):
            let sites = list.filter { $0.siteURL != nil }
            let ports = list.filter { $0.siteURL == nil }
            if !sites.isEmpty {
                card("Published", count: "\(sites.count)") {
                    ForEach(sites) { publishedSite($0) }
                }
            }
            card("Listening", count: ports.count == 1 ? "1 port" : "\(ports.count) ports") {
                if ports.isEmpty {
                    Text(verbatim: "Nothing is listening yet. Start a dev server, or type its port above.")
                        .font(.dm(12))
                        .foregroundStyle(Color.dmMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, m.space.xs)
                } else {
                    ForEach(ports) { portRow($0) }
                }
                if case let .workspace(name) = place {
                    Button { model.requestPublish(workspace: name) } label: {
                        Label("Publish a port…", systemImage: "square.and.arrow.up")
                            .font(.dm(12, weight: .medium))
                            .foregroundStyle(Color.dmMuted)
                            .padding(.vertical, m.pt(5))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, m.pt(4))
                }
            }
        }
    }

    private func card<Content: View>(_ title: String, count: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: m.pt(8)) {
            HStack {
                Text(verbatim: title).font(.dm(13, weight: .semibold)).foregroundStyle(Color.dmInk)
                Spacer(minLength: 0)
                Text(verbatim: count).font(.dm(11.5)).foregroundStyle(Color.dmMuted.opacity(0.7)).monospacedDigit()
            }
            content()
        }
        .padding(m.pt(12))
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ContextCard())
    }

    private func kindChip(_ text: String) -> some View {
        Text(verbatim: text.uppercased())
            .font(.dm(10, weight: .semibold)).kerning(0.5)
            .foregroundStyle(Color.dmMuted)
            .padding(.horizontal, m.pt(6))
            .frame(height: m.pt(18))
            .background(Color.dmBand, in: RoundedRectangle(cornerRadius: m.pt(5), style: .continuous))
            .fixedSize()
    }

    private func publishedSite(_ target: PreviewTarget) -> some View {
        VStack(alignment: .leading, spacing: m.pt(8)) {
            if let url = target.siteURL {
                SiteThumbnail(url: url, host: target.title)
                    .frame(height: m.pt(150))
                    .onTapGesture { open(target, inverted: NSEvent.modifierFlags.contains(.option)) }
            }
            HStack(spacing: m.pt(7)) {
                Circle().fill(Color.dmCalm(.success)).frame(width: m.pt(7), height: m.pt(7))
                Text(verbatim: target.title).font(.dm(12)).foregroundStyle(Color.dmLink)
                    .lineLimit(1).truncationMode(.middle)
            }
            HStack(spacing: m.pt(4)) {
                kindChip("https")
                if !target.label.isEmpty { kindChip(target.label) }
                Spacer(minLength: 0)
                DMButton("Open beside", systemImage: "rectangle.split.2x1", variant: .ghost, size: .small) {
                    open(target, forced: .inApp)
                }
                DMButton("Browser", systemImage: "arrow.up.forward.square", variant: .ghost, size: .small) {
                    open(target, forced: .defaultBrowser)
                }
            }
        }
        .contextMenu {
            Button("Open in Devmachine") { open(target, forced: .inApp) }
            Button("Open in Default Browser") { open(target, forced: .defaultBrowser) }
        }
    }

    private func portRow(_ target: PreviewTarget) -> some View {
        HStack(spacing: m.pt(6)) {
            Text(verbatim: portText(target))
                .font(.dm(12.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.dmInk)
                .frame(width: m.pt(52), alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: target.label.isEmpty ? "dev server" : target.label)
                    .font(.dm(12.5, weight: .medium)).foregroundStyle(Color.dmRowText).lineLimit(1)
                if hasTunnel(target) {
                    Text(verbatim: "tunnel open").font(.dm(11)).foregroundStyle(Color.dmCalm(.success))
                }
            }
            Spacer(minLength: 0)
            DMIconButton(systemImage: "rectangle.split.2x1", size: 12, tint: nil) { open(target, forced: .inApp) }
                .help("Open beside the terminal")
            DMIconButton(systemImage: "arrow.up.forward.square", size: 12, tint: nil) { open(target, forced: .defaultBrowser) }
                .help("Open in the browser")
            if case let .workspace(name) = place {
                DMButton("Publish", variant: .outline, size: .small) { model.requestPublish(workspace: name) }
            }
        }
        .padding(.vertical, m.pt(6))
        .padding(.horizontal, m.pt(6))
        .background(hoveredPort == target.id ? Color.dmHover : Color.clear, in: RoundedRectangle(cornerRadius: m.pt(9), style: .continuous))
        .padding(.horizontal, -m.pt(6))
        .contentShape(Rectangle())
        .onHover { hoveredPort = $0 ? target.id : (hoveredPort == target.id ? nil : hoveredPort) }
        .onTapGesture { open(target, inverted: NSEvent.modifierFlags.contains(.option)) }
        .contextMenu {
            Button("Open in Devmachine") { open(target, forced: .inApp) }
            Button("Open in Default Browser") { open(target, forced: .defaultBrowser) }
        }
    }

    private func portText(_ target: PreviewTarget) -> String {
        if case let .port(port) = target.kind { return ":\(port)" }
        return target.title
    }

    @ViewBuilder
    private var tunnelsSection: some View {
        let open = tunnels.openTunnels.filter { place == .workspace($0.key.workspace) }
        if !open.isEmpty {
            card("Tunnels", count: "\(open.count)") {
                ForEach(open) { tunnel in
                    HStack(spacing: m.space.md) {
                        Image(systemName: tunnel.state == .open ? "arrow.left.arrow.right" : "hourglass")
                            .font(.dm(10))
                            .foregroundStyle(tunnel.state == .open ? Color.dmSuccess : Color.dmMuted)
                            .frame(width: m.pt(14))
                        Text(verbatim: "localhost:\(tunnel.localPort) → \(tunnel.key.remotePort)")
                            .font(.dm(12, design: .monospaced))
                            .foregroundStyle(Color.dmRowText)
                            .lineLimit(1)
                        Spacer(minLength: m.space.xs)
                        DMIconButton(systemImage: "stop.circle", size: 12) { tunnels.stop(tunnel.key) }
                            .help("Close the tunnel")
                    }
                    .padding(.vertical, m.space.xs)
                }
            }
        }
    }

    private var hint: some View {
        let other = (model.settings?.linkOpening ?? .defaultBrowser).opposite
        let preference = model.settings?.linkOpening ?? .defaultBrowser
        return Text(verbatim: "Opens \(preference == .inApp ? "beside the terminal" : "in your default browser"). ⌥-click opens \(other == .inApp ? "beside the terminal" : "in your default browser"), once.")
            .font(.dm(11.5))
            .foregroundStyle(Color.dmMuted.opacity(0.7))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, m.pt(18))
            .padding(.vertical, m.space.md)
    }

    private func hasTunnel(_ target: PreviewTarget) -> Bool {
        guard case let .port(port) = target.kind, case let .workspace(name) = place else { return false }
        return tunnels.tunnel(for: TunnelKey(workspace: name, remotePort: port))?.state == .open
    }

    private func request(for target: PreviewTarget) -> PreviewRequest {
        switch target.kind {
        case let .port(port):
            return PreviewRequest(place: place, input: .port(port, path: ""))
        case .site:
            return PreviewRequest(place: place, input: .url(target.siteURL!))
        }
    }

    private func open(_ target: PreviewTarget, inverted: Bool) {
        previews.open(request(for: target), inverted: inverted)
    }

    private func open(_ target: PreviewTarget, forced: LinkOpening) {
        let preference = model.settings?.linkOpening ?? .defaultBrowser
        previews.open(request(for: target), inverted: preference != forced)
    }

    private func openTyped() {
        guard let parsed else { return }
        previews.open(PreviewRequest(place: place, input: parsed),
                      inverted: NSEvent.modifierFlags.contains(.option))
        address = ""
    }

    private func load(force: Bool) {
        targets.load(place, stats: stats, force: force)
    }

    private func takePendingFocus() {
        guard model.pendingPreviewField else { return }
        model.pendingPreviewField = false
        DispatchQueue.main.async { fieldFocused = true }
    }
}

private struct SiteThumbnail: View {
    let url: URL
    let host: String
    @Environment(\.dmMetrics) private var m

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: m.pt(10), style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: m.pt(4)) {
                ForEach(0..<3, id: \.self) { _ in
                    Circle().fill(Color.dmInk.opacity(0.18)).frame(width: m.pt(6), height: m.pt(6))
                }
                Text(verbatim: host).font(.dm(9.5)).foregroundStyle(Color.dmMuted).lineLimit(1)
                    .padding(.leading, m.pt(6))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, m.pt(8))
            .frame(height: m.pt(22))
            .background(Color.dmBand)
            GeometryReader { proxy in
                let scale = proxy.size.width / 1280
                SnapshotWebView(url: url)
                    .frame(width: 1280, height: proxy.size.height / scale)
                    .scaleEffect(scale, anchor: .topLeading)
                    .allowsHitTesting(false)
            }
            .clipped()
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.dmDivider, lineWidth: 1))
        .contentShape(shape)
    }
}

private struct SnapshotWebView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        if view.url?.host != url.host { view.load(URLRequest(url: url)) }
    }
}

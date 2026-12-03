import SwiftUI

struct FloatingPanel: ViewModifier {
    var fill: Color = .dmContentBg
    @Environment(\.dmMetrics) private var m

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: m.radius.panel, style: .continuous)
        content
            .background(fill)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.dmDivider, lineWidth: 1).allowsHitTesting(false))
            .padding(.vertical, m.space.md)
    }
}

extension View {
    func floatingPanel(fill: Color = .dmContentBg) -> some View {
        modifier(FloatingPanel(fill: fill))
    }
}

import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case today, timeline, history, stats, wrapped, settings

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .today: "circle.circle"
        case .timeline: "sparkles.rectangle.stack"
        case .history: "square.stack"
        case .stats: "chart.bar"
        case .wrapped: "sparkles"
        case .settings: "person.2"
        }
    }

    var filledIcon: String {
        switch self {
        case .today: "circle.circle.fill"
        case .timeline: "sparkles.rectangle.stack.fill"
        case .history: "square.stack.fill"
        case .stats: "chart.bar.fill"
        case .wrapped: "sparkles"
        case .settings: "person.2.fill"
        }
    }

    var label: String {
        switch self {
        case .today: "Today"
        case .timeline: "Activity"
        case .history: "History"
        case .stats: "Stats"
        case .wrapped: "Wrapped"
        case .settings: "You two"
        }
    }
}

/// A floating pill rather than a system tab bar, so screens keep their full-bleed dark canvas and
/// nothing squares off the bottom of the app.
struct AppTabBar: View {
    @Binding var selection: AppTab
    /// Passed in rather than read from `allCases`, because Activity only exists once the user has
    /// more than one pairing.
    var tabs: [AppTab] = AppTab.allCases
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                Button {
                    guard tab != selection else { return }
                    Haptics.tick()
                    withAnimation(Motion.snappy) { selection = tab }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab == selection ? tab.filledIcon : tab.icon)
                            .font(.system(size: 17, weight: .heavy))
                        Text(tab.label)
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                    }
                    .foregroundStyle(
                        tab == selection ? AnyShapeStyle(Grad.signature) : AnyShapeStyle(Palette.textTertiary)
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.xs)
                    .background {
                        if tab == selection {
                            RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                                .fill(Grad.signatureStops[0].opacity(0.12))
                                .matchedGeometryEffect(id: "tab", in: highlight)
                        }
                    }
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(Space.xs)
        .background(.ultraThinMaterial)
        .card(Radius.lg)
        .shadow(color: .black.opacity(0.3), radius: Space.md, y: Space.xs)
        .padding(.horizontal, Space.sm)
    }
}

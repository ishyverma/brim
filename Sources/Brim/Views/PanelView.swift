import SwiftUI

/// The opened island: tabs left of the notch, the clock right of it, one tab's content below.
struct PanelView: View {
    let island = Island.shared, theme = Theme.shared
    @Environment(\.live) private var live
    @Namespace private var pill

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(Tab.allCases) { t in
                    let on = island.tab == t
                    Button { island.open(t, pin: true) } label: {
                        Image(systemName: t.symbol).font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(on ? theme.accent : .white.opacity(0.5))
                            .frame(width: 38, height: 24)
                            .background { if on { Capsule().fill(.white.opacity(0.12)).matchedGeometryEffect(id: "tab", in: pill) } }
                    }
                    .buttonStyle(Press(scale: 0.9)).help(t.name).accessibilityLabel(t.name).accessibilityAddTraits(on ? .isSelected : [])
                }
                Spacer()
                Button { island.toggleSearch() } label: {
                    HStack(spacing: 5) { Image(systemName: "magnifyingglass"); Text(Prefs.shared.searchKey.label) }
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5)).padding(.horizontal, 9).frame(height: 24)
                }
                .buttonStyle(Press()).accessibilityLabel("Search")
                TimelineView(.everyMinute) { Text($0.date, format: .dateTime.hour().minute()).font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.9)) }
                    .padding(.leading, 4).padding(.trailing, 6)
            }
            .padding(.horizontal, 14)
            .frame(height: island.notch.height)

            ZStack(alignment: .top) {
                let here = Tab.allCases.firstIndex(of: island.tab)!
                ForEach(Array(Tab.allCases.enumerated()), id: \.element) { i, t in
                    if island.isWarm(t) {
                        // Tabs lie side by side, so each one arrives from, and leaves to, its own side.
                        page(t).padding(EdgeInsets(top: 12, leading: 16, bottom: 16, trailing: 16))
                            .frame(height: t.height, alignment: .top)
                            .modifier(Materialise(hidden: i != here, offset: CGSize(width: i < here ? -40 : 40, height: 0)))
                            .environment(\.live, live && i == here).allowsHitTesting(i == here).accessibilityHidden(i != here)
                    }
                }
            }
            .frame(height: island.tab.height, alignment: .top)
        }
        .frame(width: Island.panelWidth)
    }

    @ViewBuilder private func page(_ t: Tab) -> some View {
        switch t {
        case .today: TodayView()
        case .shelf: ShelfView()
        case .controls: ControlsView()
        case .paintings: PaintingsView()
        case .settings: SettingsView()
        }
    }
}

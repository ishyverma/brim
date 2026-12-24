import SwiftUI

/// The pill opened: its three tabs and the clock along the top, one tab's content below.
struct PanelView: View {
    let island = Island.shared, theme = Theme.shared
    @Environment(\.live) private var live
    @Namespace private var pill

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(Tab.inPill) { t in
                    let on = island.tab == t
                    Button { island.open(t, pin: true) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: t.symbol).font(.system(size: 12, weight: .semibold))
                            Text(t.name).font(.system(size: 12.5, weight: .semibold))
                        }
                        .foregroundStyle(on ? theme.accent : .white.opacity(0.5))
                        .padding(.horizontal, 12).frame(height: 28)
                        .background { if on { Capsule().fill(.white.opacity(0.12)).matchedGeometryEffect(id: "tab", in: pill) } }
                    }
                    .buttonStyle(Press(scale: 0.94)).accessibilityAddTraits(on ? .isSelected : [])
                }
                Spacer()
                Button { island.toggleSearch() } label: {
                    HStack(spacing: 5) { Image(systemName: "magnifyingglass"); Text(Prefs.shared.searchKey.label) }
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5)).padding(.horizontal, 9).frame(height: 28)
                }
                .buttonStyle(Press()).accessibilityLabel("Search")
                TimelineView(.everyMinute) { Text($0.date, format: .dateTime.hour().minute()).font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit() }
                    .padding(.leading, 6).padding(.trailing, 6)
            }
            .padding(.horizontal, 14).padding(.top, 8)
            .frame(height: 46)

            ZStack(alignment: .top) {
                let here = Tab.inPill.firstIndex(of: island.tab) ?? 0
                ForEach(Array(Tab.inPill.enumerated()), id: \.element) { i, t in
                    if island.isWarm(t) || t == island.tab {
                        // Tabs lie side by side, so each one arrives from, and leaves to, its own side.
                        page(t).padding(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
                            .frame(height: t.size.height - 46, alignment: .top)
                            .modifier(Materialise(hidden: i != here, offset: CGSize(width: i < here ? -40 : 40, height: 0)))
                            .environment(\.live, live && i == here).allowsHitTesting(i == here).accessibilityHidden(i != here)
                    }
                }
            }
            .frame(height: island.tab.size.height - 46, alignment: .top)
        }
        .frame(width: Island.panelWidth)
    }

    @ViewBuilder private func page(_ t: Tab) -> some View {
        switch t {
        case .today: TodayView()
        case .shelf: ShelfView()
        default: SettingsView()
        }
    }
}

/// What the other islands unfold into.
struct SidePanel: View {
    let tab: Tab
    var body: some View {
        Group {
            switch tab {
            case .controls: ControlsView()
            case .vitals: VitalsView()
            default: PaintingsView()
            }
        }
        .padding(16)
        .frame(width: tab.size.width, height: tab.size.height, alignment: .top)
    }
}

import SwiftUI

struct SearchView: View {
    static let width: CGFloat = 620
    @Bindable var search = Search.shared
    let island = Island.shared, theme = Theme.shared

    /// The field stays put at the bottom edge and the results rise from it, the best one nearest.
    var body: some View {
        let top = Prefs.shared.atTop
        VStack(spacing: 0) {
            if top { field } else if !search.results.isEmpty { hints }
            VStack(spacing: 0) {
                // Numbered, not named: a new list redraws the rows it has instead of making new ones.
                ForEach(top ? Array(search.results.enumerated()) : Array(search.results.enumerated().reversed()), id: \.offset) { i, r in
                    ResultRow(result: r, on: i == search.selected)
                        .contentShape(.rect)
                        .onTapGesture { search.choose(i) }
                        .onContinuousHover { if case .active = $0, search.selected != i, NSEvent.mouseLocation != Hovering.last { Hovering.last = NSEvent.mouseLocation; search.selected = i } }
                }
            }
            .background(alignment: top ? .top : .bottom) {
                if !search.results.isEmpty {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.11)).frame(height: Search.rowHeight).offset(y: (top ? 1 : -1) * CGFloat(search.selected) * Search.rowHeight)
                }
            }
            .padding(.horizontal, 10)
            if !top { field } else if !search.results.isEmpty { hints }
        }
        .frame(width: Self.width).frame(maxHeight: .infinity, alignment: top ? .top : .bottom)
        .transaction { $0.animation = nil }
    }
    private var hints: some View {
        HStack(spacing: 6) {
            Key("↑↓"); Text("move")
            Key("⌘↩").padding(.leading, 6); Text("show in Finder")
            Spacer()
            Text(search.indexing ? "Reading file names…" : String(format: "%.1f ms", search.took) + (search.fileCount > 0 ? " for \(search.fileCount.formatted()) files" : "")).monospacedDigit()
        }
        .font(.system(size: 11.5, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.42)).padding(.horizontal, 20).frame(height: 40)
    }
    private var field: some View {
        HStack(spacing: 11) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.accent)
            Field(text: $search.query, placeholder: "Apps, files, sums, or “timer 10 min”", size: 19, weight: .medium, isSearch: true, command: key).frame(height: 28)
            Key("esc")
        }
        .padding(.horizontal, 20).frame(height: 58)
    }

    /// Rows moving under a still pointer should not steal the selection.
    private enum Hovering { static var last = CGPoint.zero }

    private func key(_ s: Selector) -> Bool {
        switch s {
        case #selector(NSResponder.insertTab(_:)): search.move(1)
        case #selector(NSResponder.moveUp(_:)): search.move(Prefs.shared.atTop ? -1 : 1)
        case #selector(NSResponder.moveDown(_:)): search.move(Prefs.shared.atTop ? 1 : -1)
        case #selector(NSResponder.insertBacktab(_:)): search.move(-1)
        case #selector(NSResponder.insertNewline(_:)): search.choose(reveal: NSEvent.modifierFlags.contains(.command))
        case #selector(NSResponder.cancelOperation(_:)): island.close()
        default:
            // Command-Return arrives without a name of its own.
            if NSApp.currentEvent?.keyCode == 36 { search.choose(reveal: true) } else { return false }
        }
        return true
    }
}

struct Key: View {
    let s: String
    init(_ s: String) { self.s = s }
    var body: some View { Text(s).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).padding(.horizontal, 6).frame(height: 18).background(.white.opacity(0.1), in: .rect(cornerRadius: 5, style: .continuous)) }
}

private struct ResultRow: View {
    let result: Result, on: Bool
    let theme = Theme.shared
    var body: some View {
        HStack(spacing: 12) {
            Group {
                switch result.icon {
                case .file(let p): FileIcon(path: p)
                case .image(let i): Image(nsImage: i).resizable()
                case .symbol(let s, let c): Image(systemName: s).font(.system(size: 14, weight: .semibold)).foregroundStyle(c).frame(width: 28, height: 28).background(c.opacity(0.16), in: .rect(cornerRadius: 8, style: .continuous))
                }
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(result.title).font(.system(size: result.isAnswer ? 17 : 13.5, weight: .semibold, design: result.isAnswer ? .rounded : .default)).foregroundStyle(result.isAnswer ? theme.accent : .white).lineLimit(1).truncationMode(.middle)
                Text(result.subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if on { Text("\(result.hint) ↩").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.5)) }
        }
        .padding(.horizontal, 10).frame(height: Search.rowHeight)
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

struct SwitcherView: View {
    let switcher = Switcher.shared, theme = Theme.shared
    @Namespace private var ns
    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Switcher.card.width), spacing: 8), count: switcher.columns), spacing: 8) {
                ForEach(Array(switcher.shown.enumerated()), id: \.offset) { i, w in
                    card(i, w)
                        .background { if i == switcher.selected { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.12)).overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(theme.accent, lineWidth: 2) }.matchedGeometryEffect(id: "card", in: ns) } }
                        .contentShape(.rect)
                        .onTapGesture { switcher.pick(w) }
                }
            }
            .overlay { if switcher.shown.isEmpty { Text("No window called “\(switcher.filter)”").font(.system(size: 13)).foregroundStyle(.white.opacity(0.5)).padding(.top, 70) } }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(theme.accent)
                Text(switcher.filter.isEmpty ? "Type to find a window" : switcher.filter).font(.system(size: 13, weight: switcher.filter.isEmpty ? .regular : .semibold)).foregroundStyle(.white.opacity(switcher.filter.isEmpty ? 0.45 : 1))
                Spacer()
                if !switcher.canReach { Button { switcher.askToReach() } label: { Text("Allow choosing one of an app’s windows").fontWeight(.semibold).foregroundStyle(theme.accent) }.buttonStyle(Press()) }
                else if switcher.canSee { Key("1–9"); Text("jump"); Key("esc").padding(.leading, 5); Text("cancel") }
                else { Button { switcher.askToSee() } label: { Text("Show previews").fontWeight(.semibold).foregroundStyle(theme.accent) }.buttonStyle(Press()) }
            }
            .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4)).padding(.horizontal, 8).frame(height: 36)
        }
        .padding(.horizontal, 14).padding(.bottom, 6)
        .padding(.top, 14)
        .frame(width: switcher.size.width, height: switcher.size.height)
    }
    private func card(_ i: Int, _ w: Win) -> some View {
        VStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.05))
                if let p = switcher.pictures[w.window], w.window != 0 { Image(nsImage: p).resizable().interpolation(.high).aspectRatio(contentMode: .fit).clipShape(.rect(cornerRadius: 7, style: .continuous)).transition(.opacity) }
                else { FileIcon(path: w.path).frame(width: 46, height: 46) }
            }
            .frame(height: 98)
            .overlay(alignment: .topLeading) { if i < 9 { Text("\(i + 1)").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.85)).frame(width: 17, height: 17).background(.black.opacity(0.55), in: .rect(cornerRadius: 5, style: .continuous)).padding(5) } }
            HStack(spacing: 7) {
                FileIcon(path: w.path).frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 0) {
                    Text(w.title).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                    Text(w.app).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(8).frame(width: Switcher.card.width, height: Switcher.card.height)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}

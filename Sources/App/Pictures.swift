import SwiftUI

/// Small drawings of what to look for. The orange outline marks where to click.
enum Picture {
    struct Row {
        enum Mark { case none, on, off, tick }
        var text: String, icon: Icon?, mark = Mark.none, hot = false
        init(_ text: String, _ icon: Icon? = nil, mark: Mark = .none, hot: Bool = false) { self.text = text; self.icon = icon; self.mark = mark; self.hot = hot }
    }
    case icons([Icon])
    case menu([String], hot: Int, items: [String], hotItem: Int)
    case window(String, [Row])
    case phone(String, [Row])
    case terminal(String)
    case drag
    case field(String, String)
}

struct PictureView: View {
    let picture: Picture
    private let hot = Theme.pointer
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Theme.panel)
            RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line)
            content.padding(18)
        }.frame(height: 236).accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch picture {
        case .icons(let list):
            HStack(spacing: 28) { ForEach(Array(list.enumerated()), id: \.offset) { i, x in
                IconView(icon: x, size: x == .right ? 30 : 84).foregroundColor(x == .right ? Theme.muted : Theme.accent)
            } }
        case .menu(let bar, let h, let items, let hi):
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    IconView(icon: .apple, size: 15, filled: true).padding(.horizontal, 8)
                    ForEach(Array(bar.enumerated()), id: \.offset) { i, t in
                        Text(t).fontWeight(i == 0 ? .bold : .regular).padding(.horizontal, 9).padding(.vertical, 4)
                            .background(i == h ? Theme.line : .clear, in: RoundedRectangle(cornerRadius: 5))
                            .overlay { if i == h { RoundedRectangle(cornerRadius: 5).strokeBorder(hot, lineWidth: 2) } }
                    }
                    Spacer()
                }.padding(.vertical, 5).background(Theme.background)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                        Text(t).padding(.horizontal, 10).padding(.vertical, 5).frame(width: 220, alignment: .leading)
                            .overlay { if i == hi { RoundedRectangle(cornerRadius: 5).strokeBorder(hot, lineWidth: 2) } }
                    }
                }.padding(6).background(Theme.background, in: RoundedRectangle(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) }
                    .padding(.leading, h < 0 ? 4 : CGFloat(36 + bar.prefix(h).reduce(0) { $0 + $1.count * 7 + 24 })).padding(.top, 4)
                Spacer(minLength: 0)
            }
        case .window(let title, let rows):
            frame(title, width: 390, rows)
        case .phone(let title, let rows):
            VStack(spacing: 8) {
                Text(title).font(.system(size: 13, weight: .bold))
                rowList(rows)
                Spacer(minLength: 0)
            }.padding(12).padding(.top, 6).frame(width: 260, height: 200)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 24))
                .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(Theme.muted, lineWidth: 2) }
        case .terminal(let line):
            VStack(alignment: .leading, spacing: 12) {
                dots("Terminal")
                HStack(spacing: 8) {
                    Text("#").foregroundColor(Theme.muted)
                    Text(line).font(.system(size: 24, weight: .semibold, design: .monospaced)).foregroundColor(Theme.ink)
                }.padding(.horizontal, 10).padding(.vertical, 8)
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(hot, lineWidth: 2) }
                Text("then press Return").foregroundColor(Theme.muted)
                Spacer(minLength: 0)
            }.padding(14).frame(width: 390, height: 180, alignment: .topLeading)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
        case .drag:
            HStack(spacing: 12) {
                VStack(spacing: 10) {
                    dots("Applications")
                    IconView(icon: .chat, size: 46, filled: true).foregroundColor(Theme.accent).padding(8)
                        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(hot, lineWidth: 2) }
                    Text("BlueBubbles")
                    Spacer(minLength: 0)
                }.padding(12).frame(width: 160, height: 190).background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
                IconView(icon: .right, size: 34).foregroundColor(hot)
                frame("Full Disk Access", width: 250, [.init("Terminal", .terminal, mark: .off), .init("BlueBubbles", .chat, mark: .on, hot: true)])
            }
        case .field(let title, let value):
            VStack(alignment: .leading, spacing: 10) {
                dots(title)
                HStack {
                    Text(value).font(.system(size: 14, design: .monospaced)).foregroundColor(Theme.muted)
                    Spacer()
                    HStack(spacing: 5) { IconView(icon: .copy, size: 15); Text("Copy") }.padding(.horizontal, 10).padding(.vertical, 6)
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(hot, lineWidth: 2) }
                }.padding(8).background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
                Spacer(minLength: 0)
            }.padding(14).frame(width: 400, height: 130).background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
        }
    }

    private func dots(_ title: String) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { _ in Circle().fill(Theme.line).frame(width: 10, height: 10) }
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.muted).lineLimit(1).padding(.leading, 4)
            Spacer(minLength: 0)
        }
    }
    private func frame(_ title: String, width: CGFloat, _ rows: [Picture.Row]) -> some View {
        VStack(alignment: .leading, spacing: 10) { dots(title); rowList(rows); Spacer(minLength: 0) }
            .padding(12).frame(width: width, height: 190).background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line) }
    }
    private func rowList(_ rows: [Picture.Row]) -> some View {
        VStack(spacing: 5) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                HStack(spacing: 8) {
                    if let i = r.icon { IconView(icon: i, size: 17).foregroundColor(Theme.accent) }
                    Text(r.text).lineLimit(1)
                    Spacer(minLength: 0)
                    switch r.mark {
                    case .none: EmptyView()
                    case .on: IconView(icon: .switchOn, size: 26, filled: true).foregroundColor(Theme.safe)
                    case .off: IconView(icon: .switchOff, size: 26).foregroundColor(Theme.muted)
                    case .tick: IconView(icon: .boxOn, size: 19, filled: true).foregroundColor(Theme.accent)
                    }
                }.padding(.horizontal, 9).frame(height: 32).background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                    .overlay { if r.hot { RoundedRectangle(cornerRadius: 6).strokeBorder(hot, lineWidth: 2) } }
            }
        }
    }
}

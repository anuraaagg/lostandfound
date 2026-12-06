import SwiftUI

// White ticket blocks joined by gooey necks, like the reference's route stops.
// Each block reports its frame; the chain draws all of them (plus a neck between
// consecutive blocks) on one goo layer behind the content.

struct TicketItem: Equatable {
    let order: Int
    let bounds: Anchor<CGRect>
    let fill: Color
}

struct TicketKey: PreferenceKey {
    static var defaultValue: [TicketItem] = []
    static func reduce(value: inout [TicketItem], nextValue: () -> [TicketItem]) { value.append(contentsOf: nextValue()) }
}

extension View {
    /// Marks a view as ticket number `order` in the nearest `TicketChain`.
    func ticket(_ order: Int, fill: Color = .white) -> some View {
        // the card is painted by the chain behind (no hit testing), so the whole card has to be the tap target
        contentShape(RoundedRectangle(cornerRadius: 7))
            .anchorPreference(key: TicketKey.self, value: .bounds) { [TicketItem(order: order, bounds: $0, fill: fill)] }
    }

    /// The standard ticket label: pixel type, black on white, 38 tall.
    func ticketLabel(_ order: Int, fill: Color = .white, ink: Color = .black) -> some View {
        self.font(DS.px(16.5)).textCase(.uppercase).foregroundStyle(ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .frame(minHeight: 38)
            .ticket(order, fill: fill)
    }
}

struct TicketChain<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .backgroundPreferenceValue(TicketKey.self) { items in
                GeometryReader { geo in
                    let blocks = items.sorted { $0.order < $1.order }.map { (geo[$0.bounds], $0.fill) }
                    Canvas { ctx, _ in
                        // one goo layer per fill colour, so dark and coloured tickets get their own fillets;
                        // a neck between two colours is split, half in each layer
                        let fills = blocks.reduce(into: [Color]()) { if !$0.contains($1.1) { $0.append($1.1) } }
                        for fill in fills {
                            ctx.goo(color: fill, blur: 5) { g in
                                for (i, (r, f)) in blocks.enumerated() {
                                    if f == fill { g.fill(RoundedRectangle(cornerRadius: 7).path(in: r), with: .color(.white)) }
                                    guard i > 0 else { continue }
                                    let (p, pf) = blocks[i - 1]
                                    let n = neck(p, r)
                                    if pf == fill && f == fill { g.fill(Path(n), with: .color(.white)) }
                                    else if pf == fill { g.fill(Path(half(n, first: true, p, r)), with: .color(.white)) }
                                    else if f == fill { g.fill(Path(half(n, first: false, p, r)), with: .color(.white)) }
                                }
                            }
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .transformPreference(TicketKey.self) { $0 = [] }
    }

    private func half(_ n: CGRect, first: Bool, _ a: CGRect, _ b: CGRect) -> CGRect {
        if abs(a.minY - b.minY) < 4 {
            return first ? CGRect(x: n.minX, y: n.minY, width: n.width / 2, height: n.height) : CGRect(x: n.midX, y: n.minY, width: n.width / 2, height: n.height)
        }
        return first ? CGRect(x: n.minX, y: n.minY, width: n.width, height: n.height / 2) : CGRect(x: n.minX, y: n.midY, width: n.width, height: n.height / 2)
    }

    private func neck(_ a: CGRect, _ b: CGRect) -> CGRect {
        if abs(a.minY - b.minY) < 4 {      // same row → horizontal neck
            return CGRect(x: a.maxX - 2, y: b.midY - 8, width: b.minX - a.maxX + 4, height: 16)
        }
        let lo = max(a.minX, b.minX), hi = min(a.maxX, b.maxX)
        let cx = hi > lo ? (lo + hi) / 2 : b.midX
        return CGRect(x: cx - 16, y: a.maxY - 2, width: 32, height: b.minY - a.maxY + 4)
    }
}
